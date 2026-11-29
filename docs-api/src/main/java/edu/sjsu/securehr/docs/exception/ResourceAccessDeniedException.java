package edu.sjsu.securehr.docs.exception;

import org.springframework.security.access.AccessDeniedException;

/** Signals that the caller is not permitted to access a specific document. */
public class ResourceAccessDeniedException extends AccessDeniedException {

  private final Integer targetEmpNo;

  /** Constructs an access-denied exception carrying the target employee number. */
  public ResourceAccessDeniedException(String message, Integer targetEmpNo) {
    super(message);
    this.targetEmpNo = targetEmpNo;
  }

  /** Returns the target employee number associated with the denied document, if any. */
  public Integer getTargetEmpNo() {
    return targetEmpNo;
  }
}
