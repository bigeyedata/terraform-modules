resource "aws_lb_listener_rule" "external_restricted_paths_allow" {
  count        = length(var.external_restricted_paths) > 0 && length(var.external_restricted_paths_allowed_cidrs) > 0 ? 1 : 0
  listener_arn = aws_lb_listener.https_external.arn
  priority     = 10

  action {
    type             = "forward"
    target_group_arn = module.haproxy.target_group_arn
  }

  condition {
    host_header {
      values = [module.haproxy.dns_name]
    }
  }

  condition {
    path_pattern {
      values = var.external_restricted_paths
    }
  }

  condition {
    source_ip {
      values = var.external_restricted_paths_allowed_cidrs
    }
  }

  tags = merge({ "Name" = "${local.name}-restricted-paths-allow" }, local.tags)

  lifecycle {
    precondition {
      condition     = length(var.external_restricted_paths) + length(var.external_restricted_paths_allowed_cidrs) <= 4
      error_message = "ALB rules allow 5 condition values; the host header takes one, so external_restricted_paths and external_restricted_paths_allowed_cidrs together can have at most 4"
    }
  }
}

resource "aws_lb_listener_rule" "external_restricted_paths_deny" {
  count        = length(var.external_restricted_paths) > 0 ? 1 : 0
  listener_arn = aws_lb_listener.https_external.arn
  priority     = 11

  action {
    type = "fixed-response"

    fixed_response {
      content_type = "text/plain"
      message_body = "Forbidden"
      status_code  = "403"
    }
  }

  condition {
    host_header {
      values = [module.haproxy.dns_name]
    }
  }

  condition {
    path_pattern {
      values = var.external_restricted_paths
    }
  }

  tags = merge({ "Name" = "${local.name}-restricted-paths-deny" }, local.tags)
}

locals {
  internal_restrictions_enabled = length(var.internal_restricted_denied_cidrs) > 0 && (length(var.internal_restricted_paths) > 0 || var.internal_restrict_temporal_ui)

  internal_service_rule_priorities = {
    web          = 200
    monocle      = 201
    toretto      = 202
    datawatch    = 203
    datawork     = 204
    backfillwork = 205
    indexwork    = 206
    lineagework  = 207
    metricwork   = 208
    internalapi  = 209
    temporalui   = 210
  }

  internal_restricted_path_hosts = length(var.internal_restricted_denied_cidrs) > 0 && length(var.internal_restricted_paths) > 0 ? {
    monocle      = module.monocle.dns_name
    toretto      = module.toretto.dns_name
    datawork     = module.datawork.dns_name
    backfillwork = module.backfillwork.dns_name
    indexwork    = module.indexwork.dns_name
    lineagework  = module.lineagework.dns_name
    metricwork   = module.metricwork.dns_name
    internalapi  = module.internalapi.dns_name
  } : {}

  internal_restricted_path_priorities = {
    monocle      = 20
    toretto      = 21
    datawork     = 22
    backfillwork = 23
    indexwork    = 24
    lineagework  = 25
    metricwork   = 26
    internalapi  = 27
  }
}

resource "aws_lb_listener_rule" "internal_restricted_paths_deny" {
  for_each     = local.internal_restricted_path_hosts
  listener_arn = aws_lb_listener.https_internal.arn
  priority     = local.internal_restricted_path_priorities[each.key]

  action {
    type = "fixed-response"

    fixed_response {
      content_type = "text/plain"
      message_body = "Forbidden"
      status_code  = "403"
    }
  }

  condition {
    host_header {
      values = [each.value]
    }
  }

  condition {
    path_pattern {
      values = var.internal_restricted_paths
    }
  }

  condition {
    source_ip {
      values = var.internal_restricted_denied_cidrs
    }
  }

  tags = merge({ "Name" = "${local.name}-internal-restricted-paths-${each.key}" }, local.tags)

  lifecycle {
    precondition {
      condition     = length(var.internal_restricted_paths) + length(var.internal_restricted_denied_cidrs) <= 4
      error_message = "ALB rules allow 5 condition values; the host header takes one, so internal_restricted_paths and internal_restricted_denied_cidrs together can have at most 4"
    }
  }
}

resource "aws_lb_listener_rule" "internal_temporal_ui_deny" {
  count        = length(var.internal_restricted_denied_cidrs) > 0 && var.internal_restrict_temporal_ui ? 1 : 0
  listener_arn = aws_lb_listener.https_internal.arn
  priority     = 30

  action {
    type = "fixed-response"

    fixed_response {
      content_type = "text/plain"
      message_body = "Forbidden"
      status_code  = "403"
    }
  }

  condition {
    host_header {
      values = [module.temporalui.dns_name]
    }
  }

  condition {
    source_ip {
      values = var.internal_restricted_denied_cidrs
    }
  }

  tags = merge({ "Name" = "${local.name}-internal-temporal-ui-deny" }, local.tags)

  lifecycle {
    precondition {
      condition     = length(var.internal_restricted_denied_cidrs) <= 4
      error_message = "ALB rules allow 5 condition values; the host header takes one, so internal_restricted_denied_cidrs can have at most 4"
    }
  }
}
