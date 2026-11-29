package edu.sjsu.securehr.docs.repository;

import edu.sjsu.securehr.docs.domain.DocumentCategory;
import edu.sjsu.securehr.docs.domain.DocumentEntity;
import java.util.UUID;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

/** Persistence repository for document metadata with role-scoped visibility queries. */
public interface DocumentRepository extends JpaRepository<DocumentEntity, UUID> {

  /** Lists all documents matching optional category and owner filters (HR_ADMIN). */
  @Query(
      """
      SELECT d FROM DocumentEntity d
      WHERE (:category IS NULL OR d.category = :category)
        AND (:ownerEmpNo IS NULL OR d.ownerEmpNo = :ownerEmpNo)
      ORDER BY d.uploadedAt DESC, d.id ASC
      """)
  Page<DocumentEntity> findAllFiltered(
      @Param("category") DocumentCategory category,
      @Param("ownerEmpNo") Integer ownerEmpNo,
      Pageable pageable);

  /** Lists documents visible to a non-admin caller (all POLICY docs plus own documents). */
  @Query(
      """
      SELECT d FROM DocumentEntity d
      WHERE (d.category = edu.sjsu.securehr.docs.domain.DocumentCategory.POLICY
             OR (:callerEmpNo IS NOT NULL AND d.ownerEmpNo = :callerEmpNo))
        AND (:category IS NULL OR d.category = :category)
        AND (:ownerEmpNo IS NULL OR d.ownerEmpNo = :ownerEmpNo)
      ORDER BY d.uploadedAt DESC, d.id ASC
      """)
  Page<DocumentEntity> findVisibleFiltered(
      @Param("callerEmpNo") Integer callerEmpNo,
      @Param("category") DocumentCategory category,
      @Param("ownerEmpNo") Integer ownerEmpNo,
      Pageable pageable);
}
