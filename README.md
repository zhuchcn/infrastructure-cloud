This repo holds per-instance infrastructure definitions for my own work.

## Authentication

Before running any of the per-instance `build.sh` helpers you must:

1. Authenticate via AWS SSO:

	```bash
	aws sso login --profile <your-sso-profile>
	```

2. Point Terraform at the SSO profile you just logged into:

	```bash
	export AWS_PROFILE=<your-sso-profile>
	```

Once those steps complete, you can run the instance-specific build scripts from the repo root.
