"""Lanzar únicamente las dos EC2 del proyecto desde AWS CloudShell."""
import base64
import gzip
import json
from pathlib import Path
import sys
import boto3

root = Path(__file__).resolve().parents[1]
ec2 = boto3.client("ec2", region_name="us-east-1")
vpc = sys.argv[1]
pub = root / "publicas"
v = ec2.describe_vpcs(VpcIds=[vpc])["Vpcs"][0]
assert v["CidrBlock"] == "10.13.0.0/16" and {"Key":"Name","Value":"VPC-13"} in v["Tags"]
def filters(name):
    return [{"Name":"vpc-id","Values":[vpc]},{"Name":"tag:Name","Values":[name]}]
def one(items):
    if len(items) != 1:
        raise RuntimeError(f"Se esperaba exactamente una coincidencia y hay {len(items)}")
    return items[0]
websg = one(ec2.describe_security_groups(Filters=filters("sg-web-13"))["SecurityGroups"])
admin_cidr = one([r["CidrIp"] for p in websg["IpPermissions"] if p.get("FromPort") == 22 for r in p["IpRanges"]])
assert admin_cidr.endswith("/32")
roles = {"admin13":"administracion13","dev13":"desarrollo13","audit13":"auditoria13"}
images = ec2.describe_images(Owners=["099720109477"],Filters=[{"Name":"name","Values":["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]},{"Name":"state","Values":["available"]}])["Images"]
ami = max(images, key=lambda row: row["CreationDate"])
for host,subname,ip in [("web-13","subnet-publica-13","10.13.1.10"),("bd-13","subnet-privada-13","10.13.2.10")]:
    seen = ec2.describe_instances(Filters=filters(host)+[{"Name":"instance-state-name","Values":["pending","running","stopping","stopped"]}])["Reservations"]
    if seen:
        existing = one([i for r in seen for i in r["Instances"]])
        assert existing["PrivateIpAddress"] == ip
        print(host, existing["InstanceId"], existing["State"]["Name"], flush=True)
        continue
    isweb = host == "web-13"
    sub = one(ec2.describe_subnets(Filters=filters(subname))["Subnets"])
    sg = websg if isweb else one(ec2.describe_security_groups(Filters=filters("sg-bd-13"))["SecurityGroups"])
    files = []
    def add(name, body, mode="0600"):
        if isinstance(body,Path):
            body = body.read_text(encoding="utf-8")
        files.append({"path":"/opt/ti3062/"+name,"content":body,"permissions":mode,"owner":"root:root"})
    add("config",f"HOST={host}\nADMIN_IP={admin_cidr.split('/')[0]}\n")
    add("inscripcion.pub",pub/"inscripcion.pub")
    add("comun.sh",root/"infra/comun.sh","0700")
    role_script = "web.sh" if isweb else "bd.sh"
    add(role_script,root/("infra/"+role_script),"0700")
    if isweb:
        add("index.php",root/"caso/index.php")
    else:
        add("esquema.sql",root/"caso/esquema.sql")
        add("respaldo.sh",root/"infra/respaldo.sh")
    setup = ["set -euo pipefail", "trap 'echo TI3062_ERROR_linea_$LINENO >/dev/console' ERR"]
    if not isweb:
        setup.extend(["cp /etc/apt/sources.list.d/ubuntu.sources /opt/ti3062/ubuntu.sources.original",
                      "sed -i -E 's#^URIs:.*#URIs: http://10.13.1.10/paquetes/#' /etc/apt/sources.list.d/ubuntu.sources",
                      "for i in $(seq 1 150); do if curl -fsS --max-time 5 http://10.13.1.10/paquetes/dists/noble/InRelease -o /dev/null; then break; fi; sleep 8; done"])
    setup.extend(["bash /opt/ti3062/comun.sh","bash /opt/ti3062/"+role_script,"echo TI3062_LISTO_"+host+" >/dev/console"])
    add("iniciar.sh","#!/bin/bash\n"+"\n".join(setup)+"\n","0700")
    cfg = {"hostname":host,"preserve_hostname":False,"manage_etc_hosts":True,"disable_root":True,
           "ssh_pwauth":False,"groups":list(roles.values()),
           "users":[{"name":name,"primary_group":group,"shell":"/bin/bash","lock_passwd":True,
                     "ssh_authorized_keys":[(pub/(name+".pub")).read_text().strip()]} for name,group in roles.items()],
           "write_files":files,"runcmd":[["bash","/opt/ti3062/iniciar.sh"]]}
    payload = gzip.compress(("#cloud-config\n"+json.dumps(cfg,ensure_ascii=True)).encode())
    assert len(payload) < 16384
    def tags(kind):
        return {"ResourceType":kind,"Tags":[{"Key":"Name","Value":host},{"Key":"Proyecto","Value":"ti3062-13"}]}
    result = ec2.run_instances(ImageId=ami["ImageId"],InstanceType="t3.micro",MinCount=1,MaxCount=1,
        ClientToken="ti3062-13-"+vpc+"-"+host,UserData=payload,MetadataOptions={"HttpTokens":"required","HttpPutResponseHopLimit":1},
        CreditSpecification={"CpuCredits":"standard"},
        NetworkInterfaces=[{"DeviceIndex":0,"SubnetId":sub["SubnetId"],"PrivateIpAddress":ip,"Groups":[sg["GroupId"]],"AssociatePublicIpAddress":isweb}],
        BlockDeviceMappings=[{"DeviceName":ami["RootDeviceName"],"Ebs":{"VolumeType":"gp3","VolumeSize":8,"DeleteOnTermination":True}},
                             {"DeviceName":"/dev/sdf","Ebs":{"VolumeType":"gp3","VolumeSize":1,"DeleteOnTermination":True}}],
        TagSpecifications=[tags("instance"),tags("volume")])
    print(host,result["Instances"][0]["InstanceId"],ami["ImageId"],flush=True)

