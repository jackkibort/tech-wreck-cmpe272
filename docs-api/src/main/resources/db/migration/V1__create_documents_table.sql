CREATE TABLE documents (
    id UUID PRIMARY KEY,
    category VARCHAR(32) NOT NULL,
    title VARCHAR(200) NOT NULL,
    owner_emp_no INTEGER NULL,
    original_file_name VARCHAR(255) NOT NULL,
    content_type VARCHAR(100) NOT NULL,
    file_size BIGINT NOT NULL,
    storage_key VARCHAR(255) NOT NULL UNIQUE,
    sha256 VARCHAR(64) NOT NULL,
    uploaded_by VARCHAR(128) NOT NULL,
    uploaded_at TIMESTAMP WITH TIME ZONE NOT NULL,
    CONSTRAINT chk_documents_category CHECK (category IN ('POLICY', 'PAYSLIP', 'REVIEW')),
    CONSTRAINT chk_documents_owner CHECK (
        (category = 'POLICY' AND owner_emp_no IS NULL) OR
        (category IN ('PAYSLIP', 'REVIEW') AND owner_emp_no IS NOT NULL AND owner_emp_no > 0)
    )
);

CREATE INDEX idx_documents_category_uploaded_at ON documents (category, uploaded_at DESC);
CREATE INDEX idx_documents_owner_emp_no_uploaded_at ON documents (owner_emp_no, uploaded_at DESC);
