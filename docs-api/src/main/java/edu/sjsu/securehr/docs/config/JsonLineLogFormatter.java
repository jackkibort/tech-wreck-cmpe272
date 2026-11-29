package edu.sjsu.securehr.docs.config;

import ch.qos.logback.classic.spi.ILoggingEvent;
import ch.qos.logback.classic.spi.IThrowableProxy;
import ch.qos.logback.classic.spi.ThrowableProxyUtil;
import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Map;
import org.slf4j.event.KeyValuePair;
import org.springframework.boot.logging.structured.StructuredLogFormatter;

/** Formats application and audit log events as single-line JSON objects on stdout. */
public class JsonLineLogFormatter implements StructuredLogFormatter<ILoggingEvent> {

  public static final String AUDIT_LOGGER = "securehr.audit";
  public static final String REQUEST_ID_MDC_KEY = "request_id";

  private static final String SERVICE_NAME = "docs-api";

  private final ObjectMapper objectMapper = new ObjectMapper();

  @Override
  public String format(ILoggingEvent event) {
    Map<String, Object> line =
        AUDIT_LOGGER.equals(event.getLoggerName()) ? auditLine(event) : appLine(event);
    try {
      return objectMapper.writeValueAsString(line) + System.lineSeparator();
    } catch (JsonProcessingException e) {
      return "{\"log_type\":\"app\",\"level\":\"ERROR\",\"message\":\"unserializable log event\"}"
          + System.lineSeparator();
    }
  }

  private Map<String, Object> appLine(ILoggingEvent event) {
    Map<String, Object> line = new LinkedHashMap<>();
    line.put("timestamp", Instant.ofEpochMilli(event.getTimeStamp()).toString());
    line.put("log_type", "app");
    line.put("service", SERVICE_NAME);
    line.put("level", event.getLevel().toString());
    line.put("logger", event.getLoggerName());
    line.put("thread", event.getThreadName());
    line.put("message", event.getFormattedMessage());
    String requestId = event.getMDCPropertyMap().get(REQUEST_ID_MDC_KEY);
    if (requestId != null) {
      line.put(REQUEST_ID_MDC_KEY, requestId);
    }
    IThrowableProxy throwable = event.getThrowableProxy();
    if (throwable != null) {
      line.put("exception", ThrowableProxyUtil.asString(throwable));
    }
    return line;
  }

  private Map<String, Object> auditLine(ILoggingEvent event) {
    Map<String, Object> line = new LinkedHashMap<>();
    line.put("log_type", "audit");
    line.put("service", SERVICE_NAME);
    if (event.getKeyValuePairs() != null) {
      for (KeyValuePair pair : event.getKeyValuePairs()) {
        line.put(pair.key, pair.value);
      }
    }
    return line;
  }
}
