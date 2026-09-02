# TACC job.env skill

Copy **one** of the vendor folders into **your project** (the repo the agent should size), not into the `slurm/` helpers:


| Agent             | Copy this folder into the project                                    |
| ----------------- | -------------------------------------------------------------------- |
| Cursor            | `skills/.cursor/skills/tacc-job-env` → `.cursor/skills/tacc-job-env` |
| Claude Code       | `skills/.claude/skills/tacc-job-env` → `.claude/skills/tacc-job-env` |
| Codex / `.agents` | `skills/.agents/skills/tacc-job-env` → `.agents/skills/tacc-job-env` |


The agent inspects that project’s code, writes `config/job.env` at that project’s root, and does **not** write Slurm scripts. Queueing is `bash slurm/gen_job/job_setup.sh <project>` or `bash slurm/inf_job/inf_setup.sh <project>` from the TACC work directory (see `jobs/README.md`).

Example prompt 1: *Using the tacc-job-env skill, write config/job.env so this training job finishes as soon as possible without wasting SUs.*

Example prompt 2: *Using the tacc-job-env skill, write config/job.env so I can test my agentic architecture to ensure its wired correctly.*