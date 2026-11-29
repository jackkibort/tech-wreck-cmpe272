package edu.sjsu.securehr.docs.storage;

/** Metadata produced after storing an uploaded binary stream. */
public record StoredFile(String storageKey, long size, String sha256) {}
