package edu.sjsu.securehr.docs.exception;

/** Signals that a requested document does not exist. */
public class ResourceNotFoundException extends RuntimeException {

  /** Constructs a not-found exception with a safe client message. */
  public ResourceNotFoundException(String message) {
    super(message);
  }
}
