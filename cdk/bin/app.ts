import * as cdk from 'aws-cdk-lib';
import { Ec2LabStack } from '../lib/ec2-lab-stack';

function need(name: string): string {
  const v = process.env[name];
  if (!v) throw new Error(`Environment variable ${name} is required (the Makefile sets it for you)`);
  return v;
}

const student = need('STUDENT');
const tags = { Lab: 'ec2-lab', Student: student, Method: 'cdk' };

const app = new cdk.App();

new Ec2LabStack(app, `ec2lab-${student}-cdk`, {
  student,
  keyName: need('KEY_NAME'),
  myCidr: need('MY_CIDR'),
  linuxInstanceType: process.env.LINUX_TYPE ?? 't3.micro',
  windowsInstanceType: process.env.WINDOWS_TYPE ?? 't3.micro',
  ssmProfile: process.env.SSM_PROFILE ?? 'ec2lab-ssm-profile',
  architecture: process.env.ARCH === 'arm64' ? 'arm64' : 'x86_64',
  tags, // stack tags -> CloudFormation copies them to every resource
  // The "no bootstrap" synthesizer: deploys with YOUR credentials straight to CloudFormation.
  // The default synthesizer needs `cdk bootstrap` (S3 bucket + IAM roles), which student keys can't create.
  synthesizer: new cdk.CliCredentialsStackSynthesizer(),
});

for (const [k, v] of Object.entries(tags)) cdk.Tags.of(app).add(k, v);
