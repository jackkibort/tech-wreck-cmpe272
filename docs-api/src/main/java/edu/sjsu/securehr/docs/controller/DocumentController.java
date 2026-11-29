package edu.sjsu.securehr.docs.controller;

import edu.sjsu.securehr.docs.domain.DocumentCategory;
import edu.sjsu.securehr.docs.dto.DocumentMetadataResponse;
import edu.sjsu.securehr.docs.dto.PageResponse;
import edu.sjsu.securehr.docs.security.CurrentUser;
import edu.sjsu.securehr.docs.service.DocumentDownload;
import edu.sjsu.securehr.docs.service.DocumentService;
import java.nio.charset.StandardCharsets;
import java.util.Map;
import java.util.UUID;
import org.springframework.core.io.Resource;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RequestPart;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;

/** REST controller exposing /api/documents endpoints. */
@RestController
@RequestMapping("/api/documents")
public class DocumentController {

  private final DocumentService documentService;

  /** Constructs the document controller. */
  public DocumentController(DocumentService documentService) {
    this.documentService = documentService;
  }

  /** Internal liveness check (blocked at edge). */
  @GetMapping("/health")
  public Map<String, String> health() {
    return Map.of("status", "UP");
  }

  /** Lists documents visible to the caller with optional category and owner filters. */
  @GetMapping
  public PageResponse<DocumentMetadataResponse> listDocuments(
      CurrentUser caller,
      @RequestParam(required = false) DocumentCategory category,
      @RequestParam(required = false) Integer ownerEmpNo,
      @RequestParam(defaultValue = "0") int page,
      @RequestParam(defaultValue = "25") int size) {
    return documentService.listDocuments(caller, category, ownerEmpNo, page, size);
  }

  /** Uploads a new document (HR_ADMIN only). */
  @PostMapping(consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
  public ResponseEntity<DocumentMetadataResponse> uploadDocument(
      CurrentUser caller,
      @RequestPart("file") MultipartFile file,
      @RequestParam("category") DocumentCategory category,
      @RequestParam("title") String title,
      @RequestParam(value = "ownerEmpNo", required = false) Integer ownerEmpNo) {
    DocumentMetadataResponse created =
        documentService.uploadDocument(caller, file, category, title, ownerEmpNo);
    return ResponseEntity.status(HttpStatus.CREATED).body(created);
  }

  /** Downloads a document's binary content if the caller is authorized. */
  @GetMapping("/{id}/content")
  public ResponseEntity<Resource> downloadDocument(CurrentUser caller, @PathVariable UUID id) {
    DocumentDownload download = documentService.downloadDocument(caller, id);
    ContentDisposition disposition =
        ContentDisposition.attachment()
            .filename(download.originalFileName(), StandardCharsets.UTF_8)
            .build();
    return ResponseEntity.ok()
        .contentType(download.mediaType())
        .contentLength(download.size())
        .header(HttpHeaders.CONTENT_DISPOSITION, disposition.toString())
        .header("X-Content-Type-Options", "nosniff")
        .body(download.resource());
  }

  /** Deletes a document and its stored file (HR_ADMIN only). */
  @DeleteMapping("/{id}")
  public ResponseEntity<Void> deleteDocument(CurrentUser caller, @PathVariable UUID id) {
    documentService.deleteDocument(caller, id);
    return ResponseEntity.noContent().build();
  }
}
