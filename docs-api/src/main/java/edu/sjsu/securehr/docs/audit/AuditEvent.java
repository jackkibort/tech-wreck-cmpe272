package edu.sjsu.securehr.docs.audit;

import java.time.Instant;
import java.util.List;

/** Structured audit event matching Section 11.1 fields. */
public record AuditEvent(
    Instant timestamp,
    AuditEventType eventType,
    String actorUsername,
    Integer actorEmpNo,
    List<String> actorRoles,
    Integer targetEmpNo,
    String resource,
    AuditOutcome outcome,
    String sourceIp,
    String requestId) {

  /** Creates an immutable copy of the role list. */
  public AuditEvent {
    actorRoles = List.copyOf(actorRoles);
  }
}
