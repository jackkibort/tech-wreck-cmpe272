package edu.sjsu.securehr.docs.dto;

import java.util.List;
import org.springframework.data.domain.Page;

/** Standard paged response wrapper matching Section 0.6. */
public record PageResponse<T>(
    List<T> content, int page, int size, long totalElements, int totalPages) {

  /** Converts a Spring Data Page into a PageResponse. */
  public static <T> PageResponse<T> from(Page<T> springPage) {
    return new PageResponse<>(
        springPage.getContent(),
        springPage.getNumber(),
        springPage.getSize(),
        springPage.getTotalElements(),
        springPage.getTotalPages());
  }
}
