package edu.sjsu.securehr.docs.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

/** JPA entity representing stored document metadata. */
@Entity
@Table(name = "documents")
public class DocumentEntity {

  @Id
  @Column(name = "id", nullable = false, updatable = false)
  private UUID id;

  @Enumerated(EnumType.STRING)
  @Column(name = "category", nullable = false, length = 32)
  private DocumentCategory category;

  @Column(name = "title", nullable = false, length = 200)
  private String title;

  @Column(name = "owner_emp_no")
  private Integer ownerEmpNo;

  @Column(name = "original_file_name", nullable = false, length = 255)
  private String originalFileName;

  @Column(name = "content_type", nullable = false, length = 100)
  private String contentType;

  @Column(name = "file_size", nullable = false)
  private long fileSize;

  @Column(name = "storage_key", nullable = false, unique = true, length = 255)
  private String storageKey;

  @Column(name = "sha256", nullable = false, length = 64)
  private String sha256;

  @Column(name = "uploaded_by", nullable = false, length = 128)
  private String uploadedBy;

  @Column(name = "uploaded_at", nullable = false)
  private Instant uploadedAt;

  /** Required by JPA. */
  protected DocumentEntity() {}

  /** Constructs a new document metadata record. */
  public DocumentEntity(
      UUID id,
      DocumentCategory category,
      String title,
      Integer ownerEmpNo,
      String originalFileName,
      String contentType,
      long fileSize,
      String storageKey,
      String sha256,
      String uploadedBy,
      Instant uploadedAt) {
    this.id = id;
    this.category = category;
    this.title = title;
    this.ownerEmpNo = ownerEmpNo;
    this.originalFileName = originalFileName;
    this.contentType = contentType;
    this.fileSize = fileSize;
    this.storageKey = storageKey;
    this.sha256 = sha256;
    this.uploadedBy = uploadedBy;
    this.uploadedAt = uploadedAt;
  }

  public UUID getId() {
    return id;
  }

  public DocumentCategory getCategory() {
    return category;
  }

  public String getTitle() {
    return title;
  }

  public Integer getOwnerEmpNo() {
    return ownerEmpNo;
  }

  public String getOriginalFileName() {
    return originalFileName;
  }

  public String getContentType() {
    return contentType;
  }

  public long getFileSize() {
    return fileSize;
  }

  public String getStorageKey() {
    return storageKey;
  }

  public String getSha256() {
    return sha256;
  }

  public String getUploadedBy() {
    return uploadedBy;
  }

  public Instant getUploadedAt() {
    return uploadedAt;
  }
}
