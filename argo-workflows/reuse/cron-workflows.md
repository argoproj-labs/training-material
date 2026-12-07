A **cron workflow** is a workflow that runs on a cron schedule:

```yaml
apiVersion: argoproj.io/v1alpha1
kind: CronWorkflow
metadata:
  name: hello-cron
spec:
  schedules:
    - "* * * * *"
  workflowSpec:
    entrypoint: main
    templates:
      - name: main
        container:
          image: busybox
          command: ["echo"]
          args: ["hello world"]
```

When it should be run is set in the `schedules` field, a list of cron expressions. In the example it runs every minute.

Lets created this cron workflow:

`argo cron create hello-cronworkflow.yaml`{{execute}}

You'll need to wait for up to a minute to see the workflow run.

## Exercise

Cron workflows can be submitted immediately from the CLI or the UI. Find out how.
