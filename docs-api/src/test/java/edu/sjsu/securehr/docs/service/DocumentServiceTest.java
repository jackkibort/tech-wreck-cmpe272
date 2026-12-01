package edu.sjsu.securehr.docs.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import edu.sjsu.securehr.docs.audit.AuditEventType;
import edu.sjsu.securehr.docs.audit.AuditOutcome;
import edu.sjsu.securehr.docs.audit.AuditTrail;
import edu.sjsu.securehr.docs.config.StorageProperties;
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
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.mockito.ArgumentCaptor;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.Pageable;
import org.springframework.mock.web.MockMultipartFile;

class DocumentServiceTest {

  private static final Instant FIXED_NOW = Instant.parse("2026-11-28T12:00:00Z");

  @TempDir Path tempDir;

  private DocumentRepository repository;
  private DocumentStorage storage;
  private AuditTrail auditTrail;
  private DocumentService service;

  @BeforeEach
  void setUp() {
    repository = mock(DocumentRepository.class);
    storage = new DocumentStorage(new StorageProperties(tempDir.toString()));
    auditTrail = mock(AuditTrail.class);
    Clock clock = Clock.fixed(FIXED_NOW, ZoneOffset.UTC);
    service = new DocumentService(repository, storage, auditTrail, clock);
  }

  @Test
  void uploadPolicy_asHrAdmin_storesAndAudits() {
    CurrentUser admin = new CurrentUser("demo.hradmin", 110001, Set.of(Role.HR_ADMIN));
    byte[] pdfBytes = "%PDF-1.7\nhello world".getBytes(StandardCharsets.UTF_8);
    MockMultipartFile file =
        new MockMultipartFile("file", "handbook.pdf", "application/pdf", pdfBytes);
    when(repository.save(any(DocumentEntity.class))).thenAnswer(inv -> inv.getArgument(0));

    DocumentMetadataResponse response =
        service.uploadDocument(admin, file, DocumentCategory.POLICY, "  Employee Handbook  ", null);

    assertThat(response.title()).isEqualTo("Employee Handbook");
    assertThat(response.category()).isEqualTo(DocumentCategory.POLICY);
    assertThat(response.ownerEmpNo()).isNull();
    assertThat(response.originalFileName()).isEqualTo("handbook.pdf");
    assertThat(response.size()).isEqualTo(pdfBytes.length);
    assertThat(response.uploadedBy()).isEqualTo("demo.hradmin");
    assertThat(response.uploadedAt()).isEqualTo(FIXED_NOW);
    verify(auditTrail).record(AuditEventType.DOC_UPLOAD, AuditOutcome.ALLOWED, admin, null);
  }

  @Test
  void uploadPayslip_requiresOwnerEmpNo_andRejectsInvalidMagicBytes() {
    CurrentUser admin = new CurrentUser("demo.hradmin", 110001, Set.of(Role.HR_ADMIN));
    byte[] pdfBytes = "%PDF-1.7\npayslip".getBytes(StandardCharsets.UTF_8);
    MockMultipartFile validPdf =
        new MockMultipartFile("file", "pay.pdf", "application/pdf", pdfBytes);

    assertThatThrownBy(
            () -> service.uploadDocument(admin, validPdf, DocumentCategory.PAYSLIP, "Pay", null))
        .isInstanceOf(BadRequestException.class);

    MockMultipartFile spoofedPdf =
        new MockMultipartFile(
            "file",
            "fake.pdf",
            "application/pdf",
            "not-a-pdf-header".getBytes(StandardCharsets.UTF_8));
    assertThatThrownBy(
            () -> service.uploadDocument(admin, spoofedPdf, DocumentCategory.PAYSLIP, "Pay", 10001))
        .isInstanceOf(BadRequestException.class);
  }

  // TC-DOC-04: a non-HR upload is denied.
  @Test
  void uploadDocument_asNonAdmin_throwsAccessDenied() {
    CurrentUser employee = new CurrentUser("demo.employee", 10001, Set.of(Role.EMPLOYEE));
    MockMultipartFile file =
        new MockMultipartFile(
            "file", "policy.pdf", "application/pdf", "%PDF-1.4".getBytes(StandardCharsets.UTF_8));

    assertThatThrownBy(
            () -> service.uploadDocument(employee, file, DocumentCategory.POLICY, "Policy", null))
        .isInstanceOf(ResourceAccessDeniedException.class);
  }

  // TC-DOC-05: a non-PDF file (checked above by magic bytes) or a file over 10 MB is rejected.
  @Test
  void tcDoc05_uploadOver10Mb_isRejected() {
    CurrentUser admin = new CurrentUser("demo.hradmin", 110001, Set.of(Role.HR_ADMIN));
    byte[] tooBig = new byte[10 * 1024 * 1024 + 1];
    byte[] header = "%PDF-1.7\n".getBytes(StandardCharsets.UTF_8);
    System.arraycopy(header, 0, tooBig, 0, header.length);
    MockMultipartFile file = new MockMultipartFile("file", "big.pdf", "application/pdf", tooBig);

    assertThatThrownBy(
            () -> service.uploadDocument(admin, file, DocumentCategory.PAYSLIP, "Pay", 10001))
        .isInstanceOf(BadRequestException.class)
        .hasMessageContaining("10 MB");
    verify(repository, never()).save(any(DocumentEntity.class));
  }

  // TC-DOC-06: the file on disk is named after the document ID, never the uploaded file name,
  // so a name like "../../etc/passwd.pdf" can't choose where the file is written.
  @Test
  void tcDoc06_storedPathUsesDocumentId_notUploadedName() throws Exception {
    CurrentUser admin = new CurrentUser("demo.hradmin", 110001, Set.of(Role.HR_ADMIN));
    MockMultipartFile file =
        new MockMultipartFile(
            "file",
            "../../etc/passwd.pdf",
            "application/pdf",
            "%PDF-1.7\nreview".getBytes(StandardCharsets.UTF_8));
    when(repository.save(any(DocumentEntity.class))).thenAnswer(inv -> inv.getArgument(0));

    service.uploadDocument(admin, file, DocumentCategory.REVIEW, "Review", 10001);

    ArgumentCaptor<DocumentEntity> saved = ArgumentCaptor.forClass(DocumentEntity.class);
    verify(repository).save(saved.capture());
    DocumentEntity entity = saved.getValue();
    assertThat(entity.getStorageKey()).isEqualTo(entity.getId().toString());
    assertThat(entity.getStorageKey()).doesNotContain("passwd").doesNotContain("..");
    assertThat(entity.getOriginalFileName()).isEqualTo("passwd.pdf");
    try (var files = Files.list(tempDir)) {
      assertThat(files.map(p -> p.getFileName().toString()).toList())
          .containsExactly(entity.getStorageKey());
    }
  }

  // TC-DOC-01 (owner downloads own payslip, audited) and TC-DOC-02 (another employee → denied).
  @Test
  void downloadDocument_enforcesOwnerAndRoleVisibility() throws Exception {
    UUID docId = UUID.randomUUID();
    var stored =
        storage.store(
            docId,
            new java.io.ByteArrayInputStream("%PDF-1.4\ndata".getBytes(StandardCharsets.UTF_8)));
    DocumentEntity entity =
        new DocumentEntity(
            docId,
            DocumentCategory.PAYSLIP,
            "Nov Payslip",
            10001,
            "nov.pdf",
            "application/pdf",
            stored.size(),
            stored.storageKey(),
            stored.sha256(),
            "demo.hradmin",
            FIXED_NOW);
    when(repository.findById(docId)).thenReturn(Optional.of(entity));

    CurrentUser otherEmployee = new CurrentUser("demo.employee2", 10002, Set.of(Role.EMPLOYEE));
    assertThatThrownBy(() -> service.downloadDocument(otherEmployee, docId))
        .isInstanceOf(ResourceAccessDeniedException.class);

    CurrentUser owner = new CurrentUser("demo.employee", 10001, Set.of(Role.EMPLOYEE));
    DocumentDownload download = service.downloadDocument(owner, docId);
    assertThat(download.originalFileName()).isEqualTo("nov.pdf");
    verify(auditTrail).record(AuditEventType.DOC_DOWNLOAD, AuditOutcome.ALLOWED, owner, 10001);
  }

  @Test
  void deleteDocument_asHrAdmin_removesBlobAndMetadata() throws Exception {
    UUID docId = UUID.randomUUID();
    var stored =
        storage.store(
            docId,
            new java.io.ByteArrayInputStream("%PDF-1.4\ndata".getBytes(StandardCharsets.UTF_8)));
    DocumentEntity entity =
        new DocumentEntity(
            docId,
            DocumentCategory.REVIEW,
            "2026 Review",
            10001,
            "review.pdf",
            "application/pdf",
            stored.size(),
            stored.storageKey(),
            stored.sha256(),
            "demo.hradmin",
            FIXED_NOW);
    when(repository.findById(docId)).thenReturn(Optional.of(entity));

    CurrentUser admin = new CurrentUser("demo.hradmin", 110001, Set.of(Role.HR_ADMIN));
    service.deleteDocument(admin, docId);

    verify(repository).delete(entity);
    verify(auditTrail).record(AuditEventType.DOC_DELETE, AuditOutcome.ALLOWED, admin, 10001);
    assertThatThrownBy(() -> storage.load(stored.storageKey()))
        .isInstanceOf(ResourceNotFoundException.class);
  }

  @Test
  void listDocuments_usesAdminOrVisibleQuery() {
    CurrentUser admin = new CurrentUser("demo.hradmin", 110001, Set.of(Role.HR_ADMIN));
    CurrentUser employee = new CurrentUser("demo.employee", 10001, Set.of(Role.EMPLOYEE));
    when(repository.findAllFiltered(any(), any(), any(Pageable.class)))
        .thenReturn(new PageImpl<>(List.of()));
    when(repository.findVisibleFiltered(any(), any(), any(), any(Pageable.class)))
        .thenReturn(new PageImpl<>(List.of()));

    PageResponse<DocumentMetadataResponse> adminPage =
        service.listDocuments(admin, null, null, 0, 25);
    PageResponse<DocumentMetadataResponse> empPage =
        service.listDocuments(employee, DocumentCategory.POLICY, null, 0, 25);

    assertThat(adminPage.content()).isEmpty();
    assertThat(empPage.content()).isEmpty();
    verify(repository).findAllFiltered(any(), any(), any(Pageable.class));
    verify(repository).findVisibleFiltered(any(), any(), any(), any(Pageable.class));
  }
}
