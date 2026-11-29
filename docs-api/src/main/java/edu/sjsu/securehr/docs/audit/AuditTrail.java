package edu.sjsu.securehr.docs.audit;

import edu.sjsu.securehr.docs.security.CurrentUser;
import edu.sjsu.securehr.docs.security.Role;
import edu.sjsu.securehr.docs.web.RequestIdFilter;
import jakarta.servlet.http.HttpServletRequest;
import java.time.Clock;
import java.time.Instant;
import java.util.List;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Component;
import org.springframework.web.context.request.RequestAttributes;
import org.springframework.web.context.request.RequestContextHolder;
import org.springframework.web.context.request.ServletRequestAttributes;

/** Publishes structured audit events enriched with request context. */
@Component
public class AuditTrail {

  private final ApplicationEventPublisher publisher;
  private final Clock clock;

  /** Constructs the audit trail publisher. */
  public AuditTrail(ApplicationEventPublisher publisher, Clock clock) {
    this.publisher = publisher;
    this.clock = clock;
  }

  /** Publishes an audit event for the current request and caller. */
  public void record(
      AuditEventType type, AuditOutcome outcome, CurrentUser actor, Integer targetEmpNo) {
    HttpServletRequest request = currentRequest();
    List<String> roles =
        actor == null ? List.of() : actor.roles().stream().map(Role::name).sorted().toList();
    publisher.publishEvent(
        new AuditEvent(
            Instant.now(clock),
            type,
            actor == null ? null : actor.username(),
            actor == null ? null : actor.empNo(),
            roles,
            targetEmpNo,
            request == null ? null : request.getRequestURI(),
            outcome,
            request == null ? null : request.getRemoteAddr(),
            RequestIdFilter.currentRequestId()));
  }

  private static HttpServletRequest currentRequest() {
    RequestAttributes attributes = RequestContextHolder.getRequestAttributes();
    return attributes instanceof ServletRequestAttributes servlet ? servlet.getRequest() : null;
  }
}
