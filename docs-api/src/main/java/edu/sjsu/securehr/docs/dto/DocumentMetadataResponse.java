package edu.sjsu.securehr.docs.dto;

import edu.sjsu.securehr.docs.domain.DocumentCategory;
import edu.sjsu.securehr.docs.domain.DocumentEntity;
import java.time.Instant;
import java.util.UUID;

/** JSON representation of a document matching api-spec/documents-api.yaml. */
public record DocumentMetadataResponse(
    UUID id,
    DocumentCategory category,
    String title,
    Integer ownerEmpNo,
    String originalFileName,
    long size,
    String uploadedBy,
    Instant uploadedAt) {

  /** Maps a persisted DocumentEntity to its API response DTO. */
  public static DocumentMetadataResponse fromEntity(DocumentEntity entity) {
    return new DocumentMetadataResponse(
        entity.getId(),
        entity.getCategory(),
        entity.getTitle(),
        entity.getOwnerEmpNo(),
        entity.getOriginalFileName(),
        entity.getFileSize(),
        entity.getUploadedBy(),
        entity.getUploadedAt());
  }
}
