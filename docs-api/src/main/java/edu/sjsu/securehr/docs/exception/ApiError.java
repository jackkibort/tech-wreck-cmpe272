package edu.sjsu.securehr.docs.exception;

import org.springframework.http.HttpStatus;

/** Standard JSON error response payload. */
public record ApiError(int status, String error, String message, String requestId) {

  /** Builds an ApiError from an HTTP status and safe message. */
  public static ApiError of(HttpStatus status, String message, String requestId) {
    return new ApiError(status.value(), status.getReasonPhrase(), message, requestId);
  }
}
