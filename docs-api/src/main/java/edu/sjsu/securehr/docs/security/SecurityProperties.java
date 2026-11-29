package edu.sjsu.securehr.docs.security;

import org.springframework.boot.context.properties.ConfigurationProperties;

/** OIDC issuer and expected audience settings for the Document API. */
@ConfigurationProperties("securehr.security")
public record SecurityProperties(String issuerUri, String audience) {}
