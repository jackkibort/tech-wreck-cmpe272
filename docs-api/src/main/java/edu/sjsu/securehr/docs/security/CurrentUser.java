package edu.sjsu.securehr.docs.security;

import java.util.Collection;
import java.util.EnumSet;
import java.util.Map;
import java.util.Set;
import org.springframework.security.oauth2.jwt.Jwt;

/** Authenticated caller derived strictly from the validated Keycloak JWT. */
public record CurrentUser(String username, Integer empNo, Set<Role> roles) {

  static final String USERNAME_CLAIM = "preferred_username";
  static final String EMP_NO_CLAIM = "emp_no";
  static final String REALM_ACCESS_CLAIM = "realm_access";
  static final String ROLES_KEY = "roles";

  /** Creates a defensive immutable copy of the caller's roles. */
  public CurrentUser {
    roles = roles.isEmpty() ? Set.of() : Set.copyOf(EnumSet.copyOf(roles));
  }

  /** Extracts the caller identity and roles from a validated JWT. */
  public static CurrentUser fromToken(Jwt jwt) {
    return new CurrentUser(
        jwt.getClaimAsString(USERNAME_CLAIM), parseEmpNo(jwt.getClaim(EMP_NO_CLAIM)), roles(jwt));
  }

  /** Returns whether the caller holds the given role. */
  public boolean hasRole(Role role) {
    return roles.contains(role);
  }

  /** Returns whether the caller is linked to the specified employee number. */
  public boolean isEmployee(int otherEmpNo) {
    return empNo != null && empNo == otherEmpNo;
  }

  static Set<Role> roles(Jwt jwt) {
    Map<String, Object> realmAccess = jwt.getClaimAsMap(REALM_ACCESS_CLAIM);
    if (realmAccess == null || !(realmAccess.get(ROLES_KEY) instanceof Collection<?> names)) {
      return Set.of();
    }
    Set<Role> roles = EnumSet.noneOf(Role.class);
    for (Object name : names) {
      Role.fromClaim(String.valueOf(name)).ifPresent(roles::add);
    }
    return roles;
  }

  private static Integer parseEmpNo(Object claim) {
    if (claim instanceof Number number) {
      return number.intValue();
    }
    if (claim instanceof String text) {
      try {
        return Integer.valueOf(text.trim());
      } catch (NumberFormatException e) {
        return null;
      }
    }
    return null;
  }
}
