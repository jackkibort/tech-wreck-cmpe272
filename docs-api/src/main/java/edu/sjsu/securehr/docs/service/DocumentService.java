package edu.sjsu.securehr.docs.service;

import edu.sjsu.securehr.docs.audit.AuditEventType;
import edu.sjsu.securehr.docs.audit.AuditOutcome;
import edu.sjsu.securehr.docs.audit.AuditTrail;
import edu.sjsu.securehr.docs.domain.DocumentCategory;
import edu.sjsu.securehr.docs.domain.DocumentEntity;
import edu.sjsu.securehr.docs.dto.DocumentMetadataResponse;
import edu.sjsu.securehr.docs.dto.PageResponse;
import edu.sjsu.securehr.docs.exception.BadRequestException;
import edu.sjsu.securehr.docs.exception.ResourceAccessDeniedException;
import edu.sjsu.securehr.docs.exception.ResourceNotFoundException;
import edu.sjsu.securehr.docs.repository.DocumentRepository;
import edu.sjsu.securehr.docs.security.CurrentUser;
import edu.sjsu.securehr.docs.security.Role;
import edu.sjsu.securehr.docs.storage.DocumentStorage;
import edu.sjsu.securehr.docs.storage.StoredFile;
import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Path;
import java.time.Clock;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;
import org.springframework.core.io.Resource;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.multipart.MultipartFile;

/** Enforces document access policies, file validation, storage persistence, and audit logging. */
@Service
public class DocumentService {

  private static final long MAX_FILE_BYTES = 10L * 1024L * 1024L;
  private static final int MAX_PAGE_SIZE = 100;

  private static final Map<String, String> EXTENSION_TO_MIME =
      Map.of(
          ".pdf", MediaType.APPLICATION_PDF_VALUE,
          ".png", MediaType.IMAGE_PNG_VALUE,
          ".jpg", MediaType.IMAGE_JPEG_VALUE,
          ".jpeg", MediaType.IMAGE_JPEG_VALUE);

  private final DocumentRepository repository;
  private final DocumentStorage storage;
  private final AuditTrail auditTrail;
  private final Clock clock;

  /** Constructs the document service. */
  public DocumentService(
      DocumentRepository repository, DocumentStorage storage, AuditTrail auditTrail, Clock clock) {
    this.repository = repository;
    this.storage = storage;
    this.auditTrail = auditTrail;
    this.clock = clock;
  }

  /** Lists document metadata visible to the authenticated caller. */
  @Transactional(readOnly = true)
  public PageResponse<DocumentMetadataResponse> listDocuments(
      CurrentUser caller, DocumentCategory category, Integer ownerEmpNo, int page, int size) {
    if (page < 0 || size < 1 || size > MAX_PAGE_SIZE) {
      throw new BadRequestException("Page must be >= 0 and size must be between 1 and 100.");
    }
    if (ownerEmpNo != null && ownerEmpNo < 1) {
      throw new BadRequestException("ownerEmpNo must be a positive integer.");
    }
    PageRequest pageable = PageRequest.of(page, size);
    Page<DocumentEntity> results =
        caller.hasRole(Role.HR_ADMIN)
            ? repository.findAllFiltered(category, ownerEmpNo, pageable)
            : repository.findVisibleFiltered(caller.empNo(), category, ownerEmpNo, pageable);
    return PageResponse.from(results.map(DocumentMetadataResponse::fromEntity));
  }

  /** Validates, stores, persists, and audits a new document upload (HR_ADMIN only). */
  @Transactional
  public DocumentMetadataResponse uploadDocument(
      CurrentUser caller,
      MultipartFile file,
      DocumentCategory category,
      String title,
      Integer ownerEmpNo) {
    requireHrAdmin(caller, ownerEmpNo);
    if (file == null || file.isEmpty()) {
      throw new BadRequestException("A non-empty file is required.");
    }
    if (file.getSize() > MAX_FILE_BYTES) {
      throw new BadRequestException("Uploaded file exceeds the 10 MB limit.");
    }
    if (category == null) {
      throw new BadRequestException("Document category is required.");
    }
    String cleanTitle = normalizeTitle(title);
    Integer normalizedOwner = normalizeOwner(category, ownerEmpNo);
    String safeFileName = sanitizeFileName(file.getOriginalFilename());
    String detectedMime = detectAndVerifyMimeType(safeFileName, file);

    UUID id = UUID.randomUUID();
    StoredFile stored;
    try (InputStream stream = file.getInputStream()) {
      stored = storage.store(id, stream);
    } catch (IOException e) {
      throw new IllegalStateException("Failed to write document to storage.", e);
    }

    try {
      DocumentEntity entity =
          new DocumentEntity(
              id,
              category,
              cleanTitle,
              normalizedOwner,
              safeFileName,
              detectedMime,
              stored.size(),
              stored.storageKey(),
              stored.sha256(),
              caller.username() == null ? "unknown" : caller.username(),
              Instant.now(clock));
      DocumentEntity saved = repository.save(entity);
      auditTrail.record(
          AuditEventType.DOC_UPLOAD, AuditOutcome.ALLOWED, caller, saved.getOwnerEmpNo());
      return DocumentMetadataResponse.fromEntity(saved);
    } catch (RuntimeException e) {
      deleteQuietly(stored.storageKey());
      throw e;
    }
  }

  /** Authorizes and retrieves a document's binary stream for download. */
  @Transactional(readOnly = true)
  public DocumentDownload downloadDocument(CurrentUser caller, UUID id) {
    DocumentEntity entity =
        repository
            .findById(id)
            .orElseThrow(() -> new ResourceNotFoundException("Document not found."));
    if (!canRead(caller, entity)) {
      throw new ResourceAccessDeniedException(
          "You are not allowed to access this document.", entity.getOwnerEmpNo());
    }
    Resource resource = storage.load(entity.getStorageKey());
    auditTrail.record(
        AuditEventType.DOC_DOWNLOAD, AuditOutcome.ALLOWED, caller, entity.getOwnerEmpNo());
    return new DocumentDownload(
        resource,
        MediaType.parseMediaType(entity.getContentType()),
        entity.getOriginalFileName(),
        entity.getFileSize());
  }

  /** Deletes a document's metadata and stored blob (HR_ADMIN only). */
  @Transactional
  public void deleteDocument(CurrentUser caller, UUID id) {
    DocumentEntity entity =
        repository
            .findById(id)
            .orElseThrow(() -> new ResourceNotFoundException("Document not found."));
    requireHrAdmin(caller, entity.getOwnerEmpNo());
    repository.delete(entity);
    try {
      storage.delete(entity.getStorageKey());
    } catch (IOException e) {
      throw new IllegalStateException("Failed to remove document from storage.", e);
    }
    auditTrail.record(
        AuditEventType.DOC_DELETE, AuditOutcome.ALLOWED, caller, entity.getOwnerEmpNo());
  }

  private static boolean canRead(CurrentUser caller, DocumentEntity entity) {
    if (caller.hasRole(Role.HR_ADMIN)) {
      return true;
    }
    if (entity.getCategory() == DocumentCategory.POLICY) {
      return caller.hasRole(Role.EMPLOYEE) || caller.hasRole(Role.MANAGER);
    }
    return entity.getOwnerEmpNo() != null && caller.isEmployee(entity.getOwnerEmpNo());
  }

  private static void requireHrAdmin(CurrentUser caller, Integer targetEmpNo) {
    if (!caller.hasRole(Role.HR_ADMIN)) {
      throw new ResourceAccessDeniedException("Only HR Admins may modify documents.", targetEmpNo);
    }
  }

  private static String normalizeTitle(String title) {
    if (title == null || title.trim().isEmpty()) {
      throw new BadRequestException("Document title is required.");
    }
    String trimmed = title.trim();
    if (trimmed.length() > 200) {
      throw new BadRequestException("Document title must not exceed 200 characters.");
    }
    return trimmed;
  }

  private static Integer normalizeOwner(DocumentCategory category, Integer ownerEmpNo) {
    if (category == DocumentCategory.POLICY) {
      if (ownerEmpNo != null) {
        throw new BadRequestException("POLICY documents must not specify ownerEmpNo.");
      }
      return null;
    }
    if (ownerEmpNo == null || ownerEmpNo < 1) {
      throw new BadRequestException(
          "PAYSLIP and REVIEW documents require a valid positive ownerEmpNo.");
    }
    return ownerEmpNo;
  }

  private static String sanitizeFileName(String rawName) {
    if (rawName == null || rawName.isBlank()) {
      throw new BadRequestException("Uploaded file must include a filename.");
    }
    String baseName = Path.of(rawName).getFileName().toString().trim();
    String cleaned = baseName.replaceAll("[\\r\\n\"\\\\]", "_");
    if (cleaned.isEmpty() || cleaned.startsWith(".")) {
      throw new BadRequestException("Invalid filename.");
    }
    return cleaned.length() > 255 ? cleaned.substring(0, 255) : cleaned;
  }

  private static String detectAndVerifyMimeType(String safeFileName, MultipartFile file) {
    int dot = safeFileName.lastIndexOf('.');
    if (dot < 0) {
      throw new BadRequestException("Only PDF, PNG, and JPEG files are supported.");
    }
    String ext = safeFileName.substring(dot).toLowerCase();
    String expectedMime = EXTENSION_TO_MIME.get(ext);
    if (expectedMime == null) {
      throw new BadRequestException("Only PDF, PNG, and JPEG files are supported.");
    }
    byte[] header = readHeaderBytes(file, 8);
    if (!matchesMagicBytes(expectedMime, header)) {
      throw new BadRequestException("File contents do not match the declared file extension.");
    }
    return expectedMime;
  }

  private static byte[] readHeaderBytes(MultipartFile file, int count) {
    try (InputStream in = file.getInputStream()) {
      return in.readNBytes(count);
    } catch (IOException e) {
      throw new BadRequestException("Unable to read uploaded file.");
    }
  }

  private static boolean matchesMagicBytes(String expectedMime, byte[] header) {
    return switch (expectedMime) {
      case MediaType.APPLICATION_PDF_VALUE ->
          header.length >= 5
              && header[0] == '%'
              && header[1] == 'P'
              && header[2] == 'D'
              && header[3] == 'F'
              && header[4] == '-';
      case MediaType.IMAGE_PNG_VALUE ->
          header.length >= 8
              && (header[0] & 0xFF) == 0x89
              && header[1] == 'P'
              && header[2] == 'N'
              && header[3] == 'G'
              && header[4] == 0x0D
              && header[5] == 0x0A
              && header[6] == 0x1A
              && header[7] == 0x0A;
      case MediaType.IMAGE_JPEG_VALUE ->
          header.length >= 3
              && (header[0] & 0xFF) == 0xFF
              && (header[1] & 0xFF) == 0xD8
              && (header[2] & 0xFF) == 0xFF;
      default -> false;
    };
  }

  private void deleteQuietly(String storageKey) {
    try {
      storage.delete(storageKey);
    } catch (IOException ignored) {
      // Best-effort cleanup after database persistence failure.
    }
  }
}
