---
name: project-setup
description: Human-invoked Link project setup launcher. Use only when a human explicitly runs /skill:project-setup to create a new Link-governed project.
disable-model-invocation: true
---

# Project setup

Use only when the human explicitly invokes `/skill:project-setup` or clearly asks to run the project setup skill.

1. Start DeepWork:

   ```text
   deepwork_start_workflow(
     job_name="project_governance",
     workflow_name="init"
   )
   ```

2. If the user's original request already includes explicit values, pass them through unchanged as optional inputs:

   ```text
   project_folder, initial_project_idea
   ```

3. Follow the instructions returned by `project_governance/init`.
