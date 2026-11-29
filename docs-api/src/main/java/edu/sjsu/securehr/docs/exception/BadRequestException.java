package edu.sjsu.securehr.docs.exception;

/** Signals invalid upload metadata, unsupported file format, or malformed input. */
public class BadRequestException extends RuntimeException {

  /** Constructs a bad-request exception with a safe client message. */
  public BadRequestException(String message) {
    super(message);
  }
}
