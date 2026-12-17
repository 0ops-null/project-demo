INVENTORY_YML="./ansible/inventory.yml"
TFVARS_FILE="terraform.tfvars.json"

jq '
def is_docker_ip($ip):
  ($ip | split(".") | map(tonumber)) as [$a,$b,$c,$d]
  | ($a == 172 and ($b >= 16 and $b <= 31));

def vlan($n):
  if $n == null then empty
  else ($n | split("_")[0] | tonumber)
  end;

def third_octet($ip):
  ($ip | split(".")[2] | tonumber);

def fourth_octet($ip):
  ($ip | split(".")[3] | tonumber);

def valid_ip($ip):
  $ip != null
  and ($ip | type == "string")
  and ($ip | test("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+$"))
  and ($ip | split(".") | length == 4)
  and (is_docker_ip($ip) | not);

def valid_vc_ip($ip; $vlan_id):
  $ip != null
  and type == "string"
  and ($ip | split(".") | length == 4)
  and (third_octet($ip) == $vlan_id)
  and (is_docker_ip($ip) | not);

def all_ips($vm):
  reduce ($vm.networks // [])[] as $net (
    { result: [], used: [] };

    if ($net.ip? and valid_ip($net.ip)) then
      .result += [$net.ip] |
      .used += [$net.ip]
    else
      vlan($net.network_name) as $vlan_id |
      .used as $used |
      (
        ($vm.vc_ip // [])
        | map(select(
            valid_vc_ip(.; $vlan_id)
            and (. as $ip | ($used | index($ip) | not))
        ))
        | sort_by(fourth_octet(.))
      ) as $candidates |

      if ($candidates | length) > 0 then
        $candidates[0] as $chosen |
        .result += [$chosen] |
        .used += [$chosen]
      else
        .
      end
    end
  ) |
  .result;

def primary_ip($vm):
  (all_ips($vm))[0];

def secondary_ips($vm):
  all_ips($vm)[1:];

def host_data:
  all_ips(.) as $ips
  | {
      ansible_host: $ips[0],
      ansible_secondary_ips: ($ips[1:] // []),
      ansible_hostname: (.name | sub("-demo$"; "")),
      ansible_os: .template_name
    }
    + (
      if .ssh_port then
        {ansible_ssh_port: .ssh_port}
      else
        {}
      end
    );

{
  all: {
    children: {
      k8s_masters: {
        hosts: (
          .vms
          | map(select(.name | test("k8s-master-")))
          | map({
              (.name): host_data
            })
          | add
        )
      },

      k8s_workers: {
        hosts: (
          .vms
          | map(select(.name | test("k8s-worker-")))
          | map({
              (.name): host_data
            })
          | add
        )
      }
    }
  }
}
' terraform.tfvars.json | yq -P > ./ansible/inventory.yml

git add "$INVENTORY_YML"
git commit -m "Auto update: $INVENTORY_YML"
git push origin main