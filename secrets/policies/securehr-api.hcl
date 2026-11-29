# Least-privilege policy for the Employee API (Section 0.7).
# Grants read-only access to secret/securehr/api/* (KV v2 API path: secret/data/securehr/api/*).
path "secret/data/securehr/api/*" {
  capabilities = ["read"]
}
