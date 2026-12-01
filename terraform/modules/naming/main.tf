# Encodes the DSI "Organisational Naming Standards" in one place so every
# module gets its names from here rather than building strings itself.
#
#   org prefix        <project-code><env-type><env-index>[-<location>]   e.g. d141d01, d141d01-neu
#   resource group    <org-prefix>-<application-short-name>              e.g. d141d01-pfl
#   app service plan  <org-prefix>-<application-tier>-g<group-index>-asp e.g. d141d01-prestier-g5-asp
#   app service       <org-prefix>-<project-name>-<application-short-name> e.g. d141d01-signin-pfl
#   subnet            <org-prefix>-<application-tier>-g<group-index>-sn
#   virtual network   <org-prefix>-<project-name>-shd-vnet
#
# Not covered by the standard (GUESSES, following the same shape):
#   key vault         <org-prefix>-<project-name>-<app>-kv   (diagram shows d141p01-signin-kv / -shd-kv)
#   managed identity  <org-prefix>-<project-name>-<app>-uami
#   private endpoint  <org-prefix>-<project-name>-<app>-kv-pe

locals {
  location_suffix = {
    westeurope  = ""
    northeurope = "neu"
  }

  suffix     = local.location_suffix[var.location]
  org_prefix = format("%s%s%02d%s", var.project_code, var.environment_type, var.environment_index, local.suffix == "" ? "" : "-${local.suffix}")
  app_base   = "${local.org_prefix}-${var.project_name}-${var.app_short_name}"
}
