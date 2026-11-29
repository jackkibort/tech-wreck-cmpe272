package edu.sjsu.securehr.docs.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

/** Filesystem storage settings for uploaded documents. */
@ConfigurationProperties("securehr.storage")
public record StorageProperties(String rootPath) {}
