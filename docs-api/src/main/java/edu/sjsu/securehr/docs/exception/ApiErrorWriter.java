package edu.sjsu.securehr.docs.exception;

import com.fasterxml.jackson.databind.ObjectMapper;
import edu.sjsu.securehr.docs.web.RequestIdFilter;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Component;

/** Writes standard ApiError responses directly inside security handlers. */
@Component
public class ApiErrorWriter {

  private final ObjectMapper objectMapper;

  /** Constructs the writer with Spring's ObjectMapper. */
  public ApiErrorWriter(ObjectMapper objectMapper) {
    this.objectMapper = objectMapper;
  }

  /** Serializes an ApiError payload to the HTTP response. */
  public void write(HttpServletResponse response, HttpStatus status, String message)
      throws IOException {
    response.setStatus(status.value());
    response.setContentType(MediaType.APPLICATION_JSON_VALUE);
    response.setCharacterEncoding(StandardCharsets.UTF_8.name());
    ApiError body = ApiError.of(status, message, RequestIdFilter.currentRequestId());
    objectMapper.writeValue(response.getWriter(), body);
  }
}
