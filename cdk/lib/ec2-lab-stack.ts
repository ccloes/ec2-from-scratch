import * as cdk from 'aws-cdk-lib';
import * as ec2 from 'aws-cdk-lib/aws-ec2';
import { Construct } from 'constructs';

export interface Ec2LabProps extends cdk.StackProps {
  student: string;
  keyName: string;
  myCidr: string;
  linuxInstanceType: string;
  windowsInstanceType: string;
  ssmProfile: string; // instance profile for Session Manager ('' = none)
  architecture: 'x86_64' | 'arm64';
}

export class Ec2LabStack extends cdk.Stack {
  constructor(scope: Construct, id: string, props: Ec2LabProps) {
    super(scope, id, props);
    const prefix = `ec2lab-${props.student}-cdk`;

    // --- Network: one construct = VPC + subnet + internet gateway + route table + routes ---
    const vpc = new ec2.Vpc(this, 'Vpc', {
      vpcName: `${prefix}-vpc`,
      ipAddresses: ec2.IpAddresses.cidr('10.44.0.0/16'),
      maxAzs: 1,
      natGateways: 0, // NAT gateways cost ~$32/month each. We don't need one: the subnet is public.
      subnetConfiguration: [{ name: 'public', subnetType: ec2.SubnetType.PUBLIC, cidrMask: 24 }],
    });

    const sg = new ec2.SecurityGroup(this, 'Sg', {
      vpc,
      securityGroupName: `${prefix}-sg`,
      description: 'SSH, HTTP and RDP from your IP only',
      allowAllOutbound: true,
    });
    const me = ec2.Peer.ipv4(props.myCidr);
    sg.addIngressRule(me, ec2.Port.tcp(22), 'SSH');
    sg.addIngressRule(me, ec2.Port.tcp(80), 'HTTP');
    sg.addIngressRule(me, ec2.Port.tcp(3389), 'RDP');

    // Newest Amazon-maintained AMIs (resolved by CloudFormation from public SSM parameters).
    const linuxAmi = ec2.MachineImage.latestAmazonLinux2023({
      cpuType: props.architecture === 'arm64' ? ec2.AmazonLinuxCpuType.ARM_64 : ec2.AmazonLinuxCpuType.X86_64,
    }).getImage(this).imageId;
    const windowsAmi = ec2.MachineImage.latestWindows(
      ec2.WindowsVersion.WINDOWS_SERVER_2022_ENGLISH_FULL_BASE,
    ).getImage(this).imageId;

    const subnetId = vpc.publicSubnets[0].subnetId;
    const nic = {
      deviceIndex: '0',
      associatePublicIpAddress: true,
      subnetId,
      groupSet: [sg.securityGroupId],
    };

    const userData = [
      '#!/bin/bash',
      'dnf install -y nginx',
      'TOKEN=$(curl -s -X PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 60")',
      'IID=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/instance-id)',
      'cat > /usr/share/nginx/html/index.html <<HTML',
      "<h1>It's alive! 🚀</h1>",
      `<p>Built by <b>${props.student}</b> with <b>CDK</b> on instance $IID</p>`,
      'HTML',
      'systemctl enable --now nginx',
    ].join('\n');

    // NOTE: we use the L1 CfnInstance on purpose. The friendlier L2 `ec2.Instance` always creates an
    // IAM role + instance profile, and student credentials are (deliberately) not allowed to touch IAM.
    // Instead we attach the instructor's pre-made instance profile by name (Session Manager access).
    const linux = new ec2.CfnInstance(this, 'Linux', {
      imageId: linuxAmi,
      instanceType: props.linuxInstanceType,
      keyName: props.keyName,
      iamInstanceProfile: props.ssmProfile || undefined, // Session Manager access
      networkInterfaces: [nic],
      metadataOptions: { httpTokens: 'required' },
      blockDeviceMappings: [{ deviceName: '/dev/xvda', ebs: { volumeSize: 8, volumeType: 'gp3', deleteOnTermination: true } }],
      userData: cdk.Fn.base64(userData),
      tags: [
        { key: 'Name', value: `${prefix}-linux` },
        { key: 'Os', value: 'linux' },
      ],
    });
    linux.node.addDependency(vpc); // internet route must exist before user-data runs dnf

    const windows = new ec2.CfnInstance(this, 'Windows', {
      imageId: windowsAmi,
      instanceType: props.windowsInstanceType,
      keyName: props.keyName, // used to encrypt the Administrator password
      iamInstanceProfile: props.ssmProfile || undefined,
      networkInterfaces: [nic],
      metadataOptions: { httpTokens: 'required' },
      blockDeviceMappings: [{ deviceName: '/dev/sda1', ebs: { volumeSize: 30, volumeType: 'gp3', deleteOnTermination: true } }],
      tags: [
        { key: 'Name', value: `${prefix}-windows` },
        { key: 'Os', value: 'windows' },
      ],
    });
    windows.node.addDependency(vpc);

    new cdk.CfnOutput(this, 'LinuxPublicIp', { value: linux.attrPublicIp });
    new cdk.CfnOutput(this, 'WindowsPublicIp', { value: windows.attrPublicIp });
    new cdk.CfnOutput(this, 'WebUrl', { value: `http://${linux.attrPublicIp}` });
  }
}
