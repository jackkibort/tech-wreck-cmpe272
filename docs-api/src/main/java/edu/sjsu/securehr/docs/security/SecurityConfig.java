package edu.sjsu.securehr.docs.security;

import edu.sjsu.securehr.docs.audit.AuditEventType;
import edu.sjsu.securehr.docs.audit.AuditOutcome;
import edu.sjsu.securehr.docs.audit.AuditTrail;
import edu.sjsu.securehr.docs.config.StorageProperties;
import edu.sjsu.securehr.docs.exception.ApiErrorWriter;
import edu.sjsu.securehr.docs.exception.ResourceAccessDeniedException;
import jakarta.servlet.http.HttpServletRequest;
import java.util.List;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.core.Authentication;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.oauth2.jwt.JwtDecoder;
import org.springframework.security.oauth2.jwt.JwtDecoders;
import org.springframework.security.oauth2.jwt.NimbusJwtDecoder;
import org.springframework.security.oauth2.jwt.SupplierJwtDecoder;
import org.springframework.security.oauth2.server.resource.authentication.JwtAuthenticationConverter;
import org.springframework.security.web.AuthenticationEntryPoint;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.access.AccessDeniedHandler;
import org.springframework.web.method.support.HandlerMethodArgumentResolver;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

/** Configures OAuth2 resource server authentication, route authorization, and MVC resolvers. */
@Configuration
@EnableConfigurationProperties({SecurityProperties.class, StorageProperties.class})
public class SecurityConfig implements WebMvcConfigurer {

  private static final String[] PORTAL_ROLES = {
    Role.EMPLOYEE.name(), Role.MANAGER.name(), Role.HR_ADMIN.name()
  };

  @Override
  public void addArgumentResolvers(List<HandlerMethodArgumentResolver> resolvers) {
    resolvers.add(new CurrentUserArgumentResolver());
  }

  @Bean
  SecurityFilterChain docsSecurity(
      HttpSecurity http,
      AuthenticationEntryPoint authenticationEntryPoint,
      AccessDeniedHandler accessDeniedHandler)
      throws Exception {
    http.csrf(AbstractHttpConfigurer::disable)
        .sessionManagement(s -> s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
        .authorizeHttpRequests(auth ->
            auth.requestMatchers(HttpMethod.GET, "/api/documents/health")
                .permitAll()
                .requestMatchers(HttpMethod.GET, "/api/documents", "/api/documents/*/content")
                .hasAnyRole(PORTAL_ROLES)
                .requestMatchers(HttpMethod.POST, "/api/documents")
                .hasRole(Role.HR_ADMIN.name())
                .requestMatchers(HttpMethod.DELETE, "/api/documents/*")
                .hasRole(Role.HR_ADMIN.name())
                .anyRequest()
                .denyAll())
        .oauth2ResourceServer(oauth2 ->
            oauth2
                .jwt(jwt -> jwt.jwtAuthenticationConverter(jwtAuthenticationConverter()))
                .authenticationEntryPoint(authenticationEntryPoint))
        .exceptionHandling(e ->
            e.authenticationEntryPoint(authenticationEntryPoint)
                .accessDeniedHandler(accessDeniedHandler));
    return http.build();
  }

  @Bean
  JwtDecoder jwtDecoder(SecurityProperties properties) {
    return new SupplierJwtDecoder(() -> {
      NimbusJwtDecoder decoder =
          (NimbusJwtDecoder) JwtDecoders.fromIssuerLocation(properties.issuerUri());
      decoder.setJwtValidator(TokenValidators.forDocs(properties));
      return decoder;
    });
  }

  @Bean
  AuthenticationEntryPoint authenticationEntryPoint(ApiErrorWriter errorWriter) {
    return (request, response, exception) ->
        errorWriter.write(response, HttpStatus.UNAUTHORIZED, "A valid access token is required.");
  }

  @Bean
  AccessDeniedHandler accessDeniedHandler(ApiErrorWriter errorWriter, AuditTrail auditTrail) {
    return (request, response, exception) -> {
      Integer target =
          exception instanceof ResourceAccessDeniedException denied
              ? denied.getTargetEmpNo()
              : null;
      auditTrail.record(
          AuditEventType.ACCESS_DENIED, AuditOutcome.DENIED, currentUser(request), target);
      errorWriter.write(
          response, HttpStatus.FORBIDDEN, "You are not allowed to perform this action.");
    };
  }

  private static JwtAuthenticationConverter jwtAuthenticationConverter() {
    JwtAuthenticationConverter converter = new JwtAuthenticationConverter();
    converter.setJwtGrantedAuthoritiesConverter(new RealmRoleConverter());
    converter.setPrincipalClaimName(CurrentUser.USERNAME_CLAIM);
    return converter;
  }

  private static CurrentUser currentUser(HttpServletRequest request) {
    return request.getUserPrincipal() instanceof Authentication auth
            && auth.getPrincipal() instanceof Jwt jwt
        ? CurrentUser.fromToken(jwt)
        : null;
  }
}
