# HashiCorp Vault configuration (Section 0.7).
# Listens on the internal "app" Docker network only; never exposed on the edge.
ui = false

storage "file" {
  path = "/vault/file"
}

listener "tcp" {
  address     = "0.0.0.0:8200"
  tls_disable = 1
}

disable_mlock = true
