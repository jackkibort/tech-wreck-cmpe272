package edu.sjsu.securehr.docs.audit;

import edu.sjsu.securehr.docs.config.JsonLineLogFormatter;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;

@Component
class AuditLogListener {

  private static final Logger AUDIT = LoggerFactory.getLogger(JsonLineLogFormatter.AUDIT_LOGGER);

  @EventListener
  void onAuditEvent(AuditEvent event) {
    AUDIT
        .atInfo()
        .addKeyValue("timestamp", event.timestamp().toString())
        .addKeyValue("event_type", event.eventType().name())
        .addKeyValue("actor_username", event.actorUsername())
        .addKeyValue("actor_emp_no", event.actorEmpNo())
        .addKeyValue("actor_roles", event.actorRoles())
        .addKeyValue("target_emp_no", event.targetEmpNo())
        .addKeyValue("resource", event.resource())
        .addKeyValue("outcome", event.outcome().name())
        .addKeyValue("source_ip", event.sourceIp())
        .addKeyValue("request_id", event.requestId())
        .log(event.eventType().name());
  }
}
