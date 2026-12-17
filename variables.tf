####memory in GB, disks.size in GB

variable "vcenter_hostname" {
  type = string
}

variable "vcenter_username" {
  type = string
}

variable "vcenter_password" {
  type      = string
  sensitive = true
}

variable "datacenter_name" {
  type = string
}

variable "vm_dns" {
  type    = list(string)
  default = ["10.77.162.7", "10.77.162.8"]
}

variable "vm_search_domains" {
  type    = list(string)
  default = ["sdd.local"]
}

variable "default_eagerly_scrub" {
  type    = bool
  default = false
}

variable "default_thin_provisioned" {
  type    = bool
  default = true
}

variable "vms" {
  type = list(object({
    name           = string
    cluster        = string
    esxi_host_name = string
    cpus           = number
    memory         = number
    folder         = string
    #disk_size       = list(number)
    disks = list(object({
      size             = number
      unit_number      = number
      eagerly_scrub    = optional(bool)
      thin_provisioned = optional(bool)
    }))
    datastore_name = string
    template_name  = string
    networks = list(object({
      network_name = string
      ip           = optional(string)
      netmask      = optional(number)
      gateway      = optional(string)
    }))
    vm_moref = optional(string)
    vc_name  = optional(string)
    vc_ip    = optional(list(string))
  }))
}
