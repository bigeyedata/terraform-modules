variable "name" {
  description = "The name of the s3 bucket"
  type        = string
}

variable "tags" {
  description = "A set of tags to apply"
  type        = map(string)
  default     = {}
}

variable "retention_days" {
  description = "Retention period in days. Always applied to noncurrent object versions. Also applied to current versions when expiration_enabled is true."
  type        = number
  validation {
    condition     = var.retention_days > 0
    error_message = "retention_days must be a positive integer."
  }
}

variable "expiration_enabled" {
  description = "Whether to expire current object versions after retention_days days. When false, current versions are kept indefinitely; noncurrent versions still expire after retention_days days."
  type        = bool
  default     = true
}

variable "random_bucket_name_suffix_enabled" {
  description = <<EOF
This appends a random suffix to the end of the bucket name.  Disabling is not recommended due to potential S3 bucket
name collisions and should only be disabled to support legacy bucket names
EOF
  type        = bool
  default     = true
}

variable "secure_transport_policy_enabled" {
  description = "Attach a bucket policy that denies requests not made over HTTPS. Disable only when the caller manages the bucket policy itself and includes the same deny statement."
  type        = bool
  default     = true
}
