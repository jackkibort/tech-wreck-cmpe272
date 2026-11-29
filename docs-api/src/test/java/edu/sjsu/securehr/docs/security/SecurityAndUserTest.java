package edu.sjsu.securehr.docs.security;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.springframework.security.oauth2.jwt.Jwt;

class SecurityAndUserTest {

  @Test
  void currentUserFromToken_parsesNumericAndStringEmpNoAndRoles() {
    Jwt numericJwt =
        Jwt.withTokenValue("token")
            .header("alg", "RS256")
            .claim("preferred_username", "demo.manager")
            .claim("emp_no", 110567)
            .claim(
                "realm_access", Map.of("roles", List.of("EMPLOYEE", "MANAGER", "offline_access")))
            .build();

    CurrentUser user = CurrentUser.fromToken(numericJwt);
    assertThat(user.username()).isEqualTo("demo.manager");
    assertThat(user.empNo()).isEqualTo(110567);
    assertThat(user.roles()).containsExactlyInAnyOrder(Role.EMPLOYEE, Role.MANAGER);
    assertThat(user.isEmployee(110567)).isTrue();
    assertThat(user.isEmployee(999999)).isFalse();

    Jwt stringEmpJwt =
        Jwt.withTokenValue("token")
            .header("alg", "RS256")
            .claim("preferred_username", "demo.employee")
            .claim("emp_no", "10001")
            .claim("realm_access", Map.of("roles", List.of("EMPLOYEE")))
            .build();
    assertThat(CurrentUser.fromToken(stringEmpJwt).empNo()).isEqualTo(10001);
  }

  @Test
  void tokenValidators_checksAudience() {
    SecurityProperties props =
        new SecurityProperties("https://auth.securehr.local/realms/securehr", "securehr-docs");
    var validator = TokenValidators.forDocs(props);

    Jwt validAud =
        Jwt.withTokenValue("t")
            .header("alg", "RS256")
            .issuer("https://auth.securehr.local/realms/securehr")
            .audience(List.of("securehr-docs"))
            .issuedAt(Instant.now().minusSeconds(10))
            .expiresAt(Instant.now().plusSeconds(300))
            .build();
    assertThat(validator.validate(validAud).hasErrors()).isFalse();

    Jwt wrongAud =
        Jwt.withTokenValue("t")
            .header("alg", "RS256")
            .issuer("https://auth.securehr.local/realms/securehr")
            .audience(List.of("securehr-api"))
            .issuedAt(Instant.now().minusSeconds(10))
            .expiresAt(Instant.now().plusSeconds(300))
            .build();
    assertThat(validator.validate(wrongAud).hasErrors()).isTrue();
  }

  @Test
  void realmRoleConverter_mapsOnlyRecognizedRoles() {
    Jwt jwt =
        Jwt.withTokenValue("t")
            .header("alg", "RS256")
            .claim("realm_access", Map.of("roles", List.of("HR_ADMIN", "default-roles-securehr")))
            .build();
    RealmRoleConverter converter = new RealmRoleConverter();
    assertThat(converter.convert(jwt)).extracting("authority").containsExactly("ROLE_HR_ADMIN");
  }
}
