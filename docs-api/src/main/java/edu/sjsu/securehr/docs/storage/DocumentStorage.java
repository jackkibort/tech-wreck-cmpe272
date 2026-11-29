package edu.sjsu.securehr.docs.storage;

import edu.sjsu.securehr.docs.config.StorageProperties;
import edu.sjsu.securehr.docs.exception.ResourceNotFoundException;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.nio.file.StandardOpenOption;
import java.security.DigestInputStream;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;
import java.util.UUID;
import org.springframework.core.io.PathResource;
import org.springframework.core.io.Resource;
import org.springframework.stereotype.Component;

/** Stores and retrieves document blobs on the mounted volume with path-traversal protection. */
@Component
public class DocumentStorage {

  private final Path rootDir;

  /** Initializes storage under the configured root directory. */
  public DocumentStorage(StorageProperties properties) {
    String configured =
        properties.rootPath() == null || properties.rootPath().isBlank()
            ? "/var/lib/securehr/docs"
            : properties.rootPath();
    this.rootDir = Path.of(configured).toAbsolutePath().normalize();
  }

  /** Writes an input stream under a UUID storage key and computes its byte size and SHA-256. */
  public StoredFile store(UUID documentId, InputStream input) throws IOException {
    Files.createDirectories(rootDir);
    String storageKey = documentId.toString();
    Path target = resolveSafe(storageKey);
    Path temp = Files.createTempFile(rootDir, "upload-", ".tmp");
    try {
      MessageDigest digest = sha256Digest();
      long bytesWritten = 0L;
      try (DigestInputStream in = new DigestInputStream(input, digest);
          OutputStream out = Files.newOutputStream(temp, StandardOpenOption.WRITE)) {
        byte[] buffer = new byte[8192];
        int read;
        while ((read = in.read(buffer)) != -1) {
          out.write(buffer, 0, read);
          bytesWritten += read;
        }
      }
      Files.move(temp, target, StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE);
      return new StoredFile(storageKey, bytesWritten, HexFormat.of().formatHex(digest.digest()));
    } catch (IOException e) {
      Files.deleteIfExists(temp);
      throw e;
    }
  }

  /** Loads a stored document blob as a Spring Resource. */
  public Resource load(String storageKey) {
    Path file = resolveSafe(storageKey);
    if (!Files.isRegularFile(file)) {
      throw new ResourceNotFoundException("Document content is unavailable.");
    }
    return new PathResource(file);
  }

  /** Deletes a stored document blob if it exists. */
  public void delete(String storageKey) throws IOException {
    Files.deleteIfExists(resolveSafe(storageKey));
  }

  private Path resolveSafe(String storageKey) {
    if (storageKey == null || storageKey.isBlank()) {
      throw new IllegalArgumentException("Invalid storage key.");
    }
    Path resolved = rootDir.resolve(storageKey).normalize();
    if (!resolved.startsWith(rootDir) || resolved.equals(rootDir)) {
      throw new IllegalArgumentException("Storage path escapes root directory.");
    }
    return resolved;
  }

  private static MessageDigest sha256Digest() {
    try {
      return MessageDigest.getInstance("SHA-256");
    } catch (NoSuchAlgorithmException e) {
      throw new IllegalStateException("SHA-256 algorithm unavailable", e);
    }
  }
}
