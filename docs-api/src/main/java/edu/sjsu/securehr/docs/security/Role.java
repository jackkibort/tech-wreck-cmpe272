package edu.sjsu.securehr.docs.security;

import java.util.Optional;

/** Realm roles recognized by the SecureHR Document API. */
public enum Role {
  EMPLOYEE,
  MANAGER,
  HR_ADMIN,
  AUDITOR,
  SECUREHR_DEV;

  /** Returns the Spring Security granted authority name. */
  public String authority() {
    return "ROLE_" + name();
  }

  /** Parses a Keycloak realm_access role name into a recognized Role. */
  public static Optional<Role> fromClaim(String claim) {
    if (claim == null) {
      return Optional.empty();
    }
    try {
      return Optional.of(valueOf(claim.trim()));
    } catch (IllegalArgumentException e) {
      return Optional.empty();
    }
  }
}
