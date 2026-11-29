package edu.sjsu.securehr.docs.service;

import org.springframework.core.io.Resource;
import org.springframework.http.MediaType;

/** Bundle of file stream and HTTP metadata for document downloads. */
public record DocumentDownload(
    Resource resource, MediaType mediaType, String originalFileName, long size) {}
