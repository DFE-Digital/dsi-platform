# Keeps resources already deployed by the single-app proof of concept (feature/DSI-9233) instead of
# recreating them: the one web app and identity become the "profile" entries.
moved {
  from = module.web_app
  to   = module.web_app["profile"]
}

moved {
  from = module.identity[0]
  to   = module.identity["profile"]
}

# The PoC test secret is no longer managed by Terraform. Forget it without deleting it from the vault
# (delete it by hand if it is not wanted).
removed {
  from = module.kv_test_secret

  lifecycle {
    destroy = false
  }
}
