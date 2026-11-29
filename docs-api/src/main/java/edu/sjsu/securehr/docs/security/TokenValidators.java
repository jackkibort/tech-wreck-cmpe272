package edu.sjsu.securehr.docs.security;

import java.util.List;
import org.springframework.security.oauth2.core.DelegatingOAuth2TokenValidator;
import org.springframework.security.oauth2.core.OAuth2Error;
import org.springframework.security.oauth2.core.OAuth2TokenValidator;
import org.springframework.security.oauth2.core.OAuth2TokenValidatorResult;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.oauth2.jwt.JwtValidators;

/** Validates JWT expiry, issuer, and audience for the Document API. */
public final class TokenValidators {

  private TokenValidators() {}

  /** Builds the combined issuer and audience validator chain. */
  public static OAuth2TokenValidator<Jwt> forDocs(SecurityProperties properties) {
    return new DelegatingOAuth2TokenValidator<>(
        JwtValidators.createDefaultWithIssuer(properties.issuerUri()),
        audience(properties.audience()));
  }

  private static OAuth2TokenValidator<Jwt> audience(String expected) {
    OAuth2Error error =
        new OAuth2Error("invalid_token", "The token is not intended for this API", null);
    return jwt -> {
      List<String> audiences = jwt.getAudience();
      return audiences != null && audiences.contains(expected)
          ? OAuth2TokenValidatorResult.success()
          : OAuth2TokenValidatorResult.failure(error);
    };
  }
}
