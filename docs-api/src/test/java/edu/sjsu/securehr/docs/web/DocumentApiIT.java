package edu.sjsu.securehr.docs.web;

import static org.hamcrest.Matchers.hasSize;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.jwt;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

@SpringBootTest(properties = "spring.cloud.vault.enabled=false")
@AutoConfigureMockMvc
@Testcontainers
@org.springframework.test.context.ActiveProfiles("test")
class DocumentApiIT {

  @Container @ServiceConnection
  static PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17.5-alpine");

  @TempDir static Path tempStorage;

  @Autowired MockMvc mockMvc;
  @Autowired ObjectMapper objectMapper;

  @DynamicPropertySource
  static void configureProperties(DynamicPropertyRegistry registry) {
    registry.add("spring.cloud.vault.enabled", () -> "false");
    registry.add(
        "securehr.security.issuer-uri", () -> "https://auth.securehr.local/realms/securehr");
    registry.add("securehr.storage.root-path", () -> tempStorage.toString());
  }

  @Test
  void healthEndpoint_isPublic_andPropagatesRequestId() throws Exception {
    mockMvc
        .perform(get("/api/documents/health").header("X-Request-ID", "req-health-1"))
        .andExpect(status().isOk())
        .andExpect(header().string("X-Request-ID", "req-health-1"))
        .andExpect(jsonPath("$.status").value("UP"));
  }

  @Test
  void unauthenticatedAndAuditorRequests_areRejected() throws Exception {
    mockMvc
        .perform(get("/api/documents"))
        .andExpect(status().isUnauthorized())
        .andExpect(jsonPath("$.status").value(401));

    mockMvc
        .perform(
            get("/api/documents")
                .with(
                    jwt()
                        .jwt(j ->
                            j.claim("preferred_username", "demo.auditor")
                                .claim("realm_access", Map.of("roles", List.of("AUDITOR"))))
                        .authorities(new SimpleGrantedAuthority("ROLE_AUDITOR"))))
        .andExpect(status().isForbidden())
        .andExpect(jsonPath("$.status").value(403));
  }

  @Test
  void fullLifecycle_uploadListDownloadDelete_enforcesRoleAndOwnerAccess() throws Exception {
    var hrAdminJwt =
        jwt()
            .jwt(j ->
                j.claim("preferred_username", "demo.hradmin")
                    .claim("emp_no", 110001)
                    .claim("realm_access", Map.of("roles", List.of("EMPLOYEE", "HR_ADMIN"))))
            .authorities(
                new SimpleGrantedAuthority("ROLE_EMPLOYEE"),
                new SimpleGrantedAuthority("ROLE_HR_ADMIN"));

    var ownerJwt =
        jwt()
            .jwt(j ->
                j.claim("preferred_username", "demo.employee")
                    .claim("emp_no", 10001)
                    .claim("realm_access", Map.of("roles", List.of("EMPLOYEE"))))
            .authorities(new SimpleGrantedAuthority("ROLE_EMPLOYEE"));

    var otherEmpJwt =
        jwt()
            .jwt(j ->
                j.claim("preferred_username", "demo.employee2")
                    .claim("emp_no", 10002)
                    .claim("realm_access", Map.of("roles", List.of("EMPLOYEE"))))
            .authorities(new SimpleGrantedAuthority("ROLE_EMPLOYEE"));

    byte[] pdfBytes = "%PDF-1.7\nConfidential Payslip".getBytes(StandardCharsets.UTF_8);
    MockMultipartFile file =
        new MockMultipartFile("file", "payslip-10001.pdf", "application/pdf", pdfBytes);

    // Non-admin upload is forbidden
    mockMvc
        .perform(
            multipart("/api/documents")
                .file(file)
                .param("category", "PAYSLIP")
                .param("title", "Nov Payslip")
                .param("ownerEmpNo", "10001")
                .with(ownerJwt))
        .andExpect(status().isForbidden());

    // HR Admin uploads payslip
    MvcResult uploadResult =
        mockMvc
            .perform(
                multipart("/api/documents")
                    .file(file)
                    .param("category", "PAYSLIP")
                    .param("title", "Nov Payslip")
                    .param("ownerEmpNo", "10001")
                    .with(hrAdminJwt))
            .andExpect(status().isCreated())
            .andExpect(jsonPath("$.category").value("PAYSLIP"))
            .andExpect(jsonPath("$.ownerEmpNo").value(10001))
            .andReturn();

    JsonNode created = objectMapper.readTree(uploadResult.getResponse().getContentAsString());
    String docId = created.get("id").asText();

    // Owner sees and downloads their payslip
    mockMvc
        .perform(get("/api/documents").with(ownerJwt))
        .andExpect(status().isOk())
        .andExpect(jsonPath("$.content", hasSize(1)));

    mockMvc
        .perform(get("/api/documents/" + docId + "/content").with(ownerJwt))
        .andExpect(status().isOk())
        .andExpect(content().bytes(pdfBytes));

    // Another employee cannot list or download it
    mockMvc
        .perform(get("/api/documents").with(otherEmpJwt))
        .andExpect(status().isOk())
        .andExpect(jsonPath("$.content", hasSize(0)));

    mockMvc
        .perform(get("/api/documents/" + docId + "/content").with(otherEmpJwt))
        .andExpect(status().isForbidden());

    // HR Admin deletes it
    mockMvc
        .perform(delete("/api/documents/" + docId).with(hrAdminJwt))
        .andExpect(status().isNoContent());

    mockMvc
        .perform(get("/api/documents/" + docId + "/content").with(hrAdminJwt))
        .andExpect(status().isNotFound());
  }
}
