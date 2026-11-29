package edu.sjsu.securehr.docs.audit;

/** Audit event types emitted by the Document API. */
public enum AuditEventType {
  DOC_UPLOAD,
  DOC_DOWNLOAD,
  DOC_DELETE,
  ACCESS_DENIED
}
