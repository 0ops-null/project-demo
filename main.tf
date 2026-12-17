data "vsphere_datacenter" "dc" {
  name = var.datacenter_name
}


data "vsphere_compute_cluster" "clusters" {
  for_each      = toset([for vm in var.vms : vm.cluster])
  name          = each.key
  datacenter_id = data.vsphere_datacenter.dc.id
}

locals {

  sdd_cloud_vms = [for vm in var.vms : vm if vm.cluster == "SDD-Cloud"]
  esxi_hosts    = { for vm in var.vms : vm.esxi_host_name => vm... }
  datastores    = { for vm in var.vms : vm.datastore_name => vm... }
  templates     = toset([for vm in var.vms : vm.template_name])
  all_networks  = toset(flatten([for vm in var.vms : [for net in vm.networks : net.network_name]]))
}

data "vsphere_host" "host" {
  for_each      = local.esxi_hosts
  name          = each.key
  datacenter_id = data.vsphere_datacenter.dc.id
}

data "vsphere_datastore" "datastore" {
  for_each      = local.datastores
  name          = each.key
  datacenter_id = data.vsphere_datacenter.dc.id
}

data "vsphere_network" "network" {
  for_each      = local.all_networks
  name          = each.key
  datacenter_id = data.vsphere_datacenter.dc.id
}

data "vsphere_virtual_machine" "template" {
  for_each      = local.templates
  name          = each.value
  datacenter_id = data.vsphere_datacenter.dc.id
}

resource "vsphere_virtual_machine" "vm" {

  lifecycle {
    ignore_changes = [
      network_interface,
      clone[0].customize[0].network_interface,
      clone[0].customize[0].ipv4_gateway,
      clone[0].customize[0].dns_server_list,
      clone[0].customize[0].dns_suffix_list,
      extra_config

    ]
  }

  for_each = { for vm in var.vms : vm.name => vm }

  name             = each.value.name
  num_cpus         = each.value.cpus
  memory           = each.value.memory
  folder           = each.value.folder
  resource_pool_id = data.vsphere_compute_cluster.clusters[each.value.cluster].resource_pool_id
  datastore_id     = data.vsphere_datastore.datastore[each.value.datastore_name].id
  firmware         = "efi"
  guest_id         = data.vsphere_virtual_machine.template[each.value.template_name].guest_id
  scsi_type        = data.vsphere_virtual_machine.template[each.value.template_name].scsi_type

  wait_for_guest_net_timeout = 0
  wait_for_guest_ip_timeout  = 0

  dynamic "network_interface" {
    for_each = each.value.networks
    content {
      network_id   = data.vsphere_network.network[network_interface.value.network_name].id
      adapter_type = "vmxnet3"
    }
  }

  disk {
    label       = "disk0"
    size        = each.value.disks[0].size
    unit_number = each.value.disks[0].unit_number

    eagerly_scrub = coalesce(
      each.value.disks[0].eagerly_scrub,
      var.default_eagerly_scrub
    )

    thin_provisioned = coalesce(
      each.value.disks[0].thin_provisioned,
      var.default_thin_provisioned
    )
  }

  dynamic "disk" {
    for_each = slice(each.value.disks, 1, length(each.value.disks))

    content {
      label       = "disk${disk.key + 1}"
      size        = disk.value.size
      unit_number = disk.value.unit_number

      eagerly_scrub = coalesce(
        disk.value.eagerly_scrub,
        var.default_eagerly_scrub
      )

      thin_provisioned = coalesce(
        disk.value.thin_provisioned,
        var.default_thin_provisioned
      )
    }
  }

  clone {
    template_uuid = data.vsphere_virtual_machine.template[each.value.template_name].id

    customize {
      linux_options {
        host_name = each.value.name
        domain    = "sdd.local"
      }

      dynamic "network_interface" {

        for_each = each.value.networks

        content {
          ipv4_address = try(network_interface.value.ip, null)
          ipv4_netmask = try(network_interface.value.netmask, null)
        }
      }

      ipv4_gateway = try(
        (tolist([
          for nic in each.value.networks : nic.gateway
          if try(nic.gateway, "") != "" && try(nic.gateway, null) != null
        ]))[0],
        null
      )


      dns_server_list = var.vm_dns
      dns_suffix_list = var.vm_search_domains
    }
  }

  extra_config = {
    "guestinfo.userdata" = base64encode(
      templatefile("${path.module}/cloudinit/user-data.tpl", {
        hostname = each.value.name
    }))
    "guestinfo.userdata.encoding" = "base64"
  }
}
