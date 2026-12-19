# Terraform

Manages the synthetic probe container (`prodwatch-blackbox`) that checks the public health
endpoint from outside the application. It runs from the official Terraform Docker image, so
nothing has to be installed on the host.

    ./scripts/tf.sh init
    ./scripts/tf.sh plan
    ./scripts/tf.sh apply -auto-approve
    ./scripts/drift_check.sh        # exit code 0 = no drift, 2 = drift detected

State is kept locally in `terraform.tfstate`, which is git-ignored. In a team, use a remote backend.
