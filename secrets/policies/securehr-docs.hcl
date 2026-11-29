# Least-privilege policy for the Document API (Section 0.7).
# Grants read-only access to secret/securehr/docs/* (KV v2 API path: secret/data/securehr/docs/*).
path "secret/data/securehr/docs/*" {
  capabilities = ["read"]
}
