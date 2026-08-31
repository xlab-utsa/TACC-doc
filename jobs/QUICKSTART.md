# Vista GPU job quickstart

In this quickstart you will submit (not run) a job from a **login node**, then monitor that same job on the allocated **compute node**.

To prepare open **Two terminals:** one will be **SSH’d into TACC(Vista)** (terminal A). Then have a **second terminal on your computer** open for `scp` (terminal B).

---

## 0. Before you connect

1. Make sure you have an Active TACC account: [https://tacc.utexas.edu/portal](https://tacc.utexas.edu/portal)
2. MFA paired: TACC Accounts Portal → **Multi-Factor Auth**
  [https://docs.tacc.utexas.edu/basics/mfa/](https://docs.tacc.utexas.edu/basics/mfa/)
3. You must have a allocation that includes **Vista** (This quickstart does generalize across allocations, after SSHing)
4. In the portal, find your **Project Charge Code** (short code, not the long project title). Paste that into `#SBATCH -A` in your vista_gh_dev_gpu_matmul.slurm file.

You do **not** need to create an SSH certificate. Login is **TACC password + MFA token** or just the token if you set up an ssh-key. If you use linux you can also bypass both is you reuse one autheniticated session connection through ControlPersist. Do **not** run `ssh-keygen` on their clusters as they have a unique key-pairing system for job scripts on their clusters, which may break if you key-gen there.

---



## 1. Edit the Slurm script on your computer

Open `jobs/vista_gh_dev_gpu_matmul.slurm`.

Verify the first line of the file is exactly:

```bash
#!/bin/bash
```

Nothing else on that line. Then at the `#SBATCH` lines. Change **two** of them:


| Line                                  | What to put                                                               |
| ------------------------------------- | ------------------------------------------------------------------------- |
| `#SBATCH -A YOUR_ALLOCATION`          | Your portal **Project Charge Code** in the project portal                 |
| `#SBATCH --mail-user=you@my.usta.edu` | **Your** email. Replace the placeholder. Example shape: `you@my.usta.edu` |


Keep `--mail-type=all` if you want begin/end/fail mail.

This job uses queue `gh-dev` (Grace-Hopper GPU, not CPU queue `gg`). Wall time in the script is a **maximum**. TACC still bills at least **15 minutes** of SUs per job even if it finishes sooner.

Save the file. Keep `jobs/gpu_matmul.py` next to it; both must go to Vista.

See the slurm script for information on each SBATCH command and functionality for queuing jobs under specific configs.

---



## 2. SSH to Vista (terminal A — leave this open)

Replace `YOUR_TACC_USERNAME` with your TACC portal username.

**Windows:**

```powershell
ssh -m hmac-sha2-512 YOUR_TACC_USERNAME@vista.tacc.utexas.edu
```

If a plain `ssh` dies with `Corrupted MAC on input`, keep `-m hmac-sha2-512` (TACC documents this for Windows). Optional extra:

```powershell
ssh -o PubkeyAuthentication=no -c aes256-ctr -m hmac-sha2-512 YOUR_TACC_USERNAME@vista.tacc.utexas.edu
```

**Linux:**

```bash
ssh YOUR_TACC_USERNAME@vista.tacc.utexas.edu
```

If you hit a MAC/cipher error, match the Windows flags:

```bash
ssh -m hmac-sha2-512 YOUR_TACC_USERNAME@vista.tacc.utexas.edu
```

Then, **Windows and Linux** (prompts are the same):

1. If asked `Are you sure you want to continue connecting?` type `yes`
2. **Password:** TACC portal password
3. **TACC Token Code:** 6 digits from the authenticator app (or SMS)

You should see a prompt like `login1.vista(1)$`. 

**Windows** (after you are on Vista — this is bash on the login node):

```bash
hostname
/usr/local/etc/taccinfo
```

**Linux** (after you are on Vista — same commands):

```bash
hostname
/usr/local/etc/taccinfo
```

`hostname` should look like `login1.vista.tacc.utexas.edu`. `vista.tacc.utexas.edu` round-robins among login nodes **when you connect**, not when you type `ls`.

The **Name** in “Project balances” must match `#SBATCH -A`. Quotas for `$HOME` / `$WORK` / `$SCRATCH` are in the table below that.

---



## 3. Copy files from your computer (terminal B — not the SSH window)

**Stay logged in on terminal A.** On your **second** terminal on your PC scp your local files into your vista allocation.

**Windows:**

```powershell
cd C:\Users\YOUR_WINDOWS_USER\Downloads\TACC-doc
scp -o MACs=hmac-sha2-512 jobs\vista_gh_dev_gpu_matmul.slurm jobs\gpu_matmul.py YOUR_TACC_USERNAME@vista.tacc.utexas.edu:~/
```

**Linux:**

```bash
cd ~/Downloads/TACC-doc
scp jobs/vista_gh_dev_gpu_matmul.slurm jobs/gpu_matmul.py YOUR_TACC_USERNAME@vista.tacc.utexas.edu:~/
```

Fix `cd` if your clone is elsewhere. Password + token again.

`scp` **source** = files on the laptop. **Destination** = `user@vista:~/` (your Vista home). Always run this from **terminal B**, never from the Vista prompt with a laptop-only path.

Go back to **terminal A** (already on Vista) and check.

**Windows** (on Vista):

```bash
ls -l ~/vista_gh_dev_gpu_matmul.slurm ~/gpu_matmul.py
```

**Linux** (on Vista — same):

```bash
ls -l ~/vista_gh_dev_gpu_matmul.slurm ~/gpu_matmul.py
```

---



## 4. Queue the job (terminal A — login node)

These run **on Vista**. Syntax is the same; only your local SSH client differed.

**Windows** (on Vista):

```bash
cd ~
sbatch vista_gh_dev_gpu_matmul.slurm
```

**Linux** (on Vista):

```bash
cd ~
sbatch vista_gh_dev_gpu_matmul.slurm
```

Success looks like `Submitted batch job 956028`. `sbatch` only **queues** the job. It does **not** run Python on the login node. You cannot `sbatch` from a compute node.

This is **not** first-come-first-served. `gh-dev` often allows **1** running job. Live limits:

**Windows** (on Vista):

```bash
qlimits
```

**Linux** (on Vista):

```bash
qlimits
```

---



## 5. Check status (terminal A)

**Windows** (on Vista):

```bash
squeue -u $YOUR_USERNAME
showq -u
```

**Linux** (on Vista):

```bash
squeue -u $YOUR_USERNAME
showq -u
```


| `ST - Job State` | Meaning                                                                                          |
| ---------------- | ------------------------------------------------------------------------------------------------ |
| `PD`             | Waiting. Last column is a **reason** (`Resources`, `Priority`, …), not a node you can SSH to     |
| `R`              | **Running.** Last column is the compute hostname (example: `c642-052`). You may SSH **only** now |
| `CG`             | Completing. Too late to SSH to the node                                                          |
| (empty `squeue`) | Job already finished                                                                             |


Optional:

**Windows** (on Vista):

```bash
scontrol show job=JOBID
sacct -j JOBID --format=JobID,State,ExitCode,Elapsed,Timelimit,NodeList
```

**Linux** (on Vista):

```bash
scontrol show job=JOBID
sacct -j JOBID --format=JobID,State,ExitCode,Elapsed,Timelimit,NodeList
```

---



## 6. Tail the job’s terminal output (terminal A — still on the login node)

Stdout is `~/gpu_matmul.oJOBID`. Stderr is `~/gpu_matmul.eJOBID`. Replace `JOBID` with your JOBID number shown in squeue or showq.

**Windows** (on Vista):

```bash
tail -f ~/gpu_matmul.oJOBID
```

**Linux** (on Vista):

```bash
tail -f ~/gpu_matmul.oJOBID
```

Example: `tail -f ~/gpu_matmul.o956069`.

You should see the device name, then a line about every 10 seconds (`iter=... elapsed_s=...`). This is the gpu_matmul.py script output. **Ctrl+C** stops `tail` only. It does **not** kill the job.

Python also copies itself to `$SCRATCH/gpu_matmul_JOBID`. `$SCRATCH` is purged after **10 days** unused.

---



## 7. SSH into the compute node (only if `ST` is `R`)

Once your job is actively running, you can `ssh` **from the login node to the compute node**

**Windows** (on Vista login):

```bash
squeue -u $YOUR_USERNAME
ssh $NODE_ID
```

**Linux** (on Vista login):

```bash
squeue -u $YOUR_USERNAME
ssh $NODE_ID
```

Type `yes` if asked about the host key.

If you see `Access denied: user ... has no active jobs on this node`, the job is not `R` on that node, or it was and ended early/catastrophically. TACC only allows SSH to a node **you currently own**.

To watch `tail` and `nvidia-smi` at once, open another **terminal A-style** SSH to Vista (same Windows/Linux `ssh` as step 2), then `ssh NODE` in one and `tail -f` in the other.

---



## 8. Live hardware: `top` and `nvidia-smi`

On the **compute** node your SSH'd into

**Windows** (on compute node):

```bash
top
```

**Linux** (on compute node):

```bash
top
```

Find your `python3` line. Press `1` for per-core CPU, `q` to quit `top`.

**Windows** (on compute node):

```bash
nvidia-smi
watch -n 1 nvidia-smi
```

**Linux** (on compute node):

```bash
nvidia-smi
watch -n 1 nvidia-smi
```

Ctrl+C stops `watch`. You are still on the compute node.

This **will not work** as a hardware monitor for **non-NVIDIA** devices - Obviously (for example Intel Ponte Vecchio GPU's on Stampede3 `pvc`, AMD GPUs, or CPU-only nodes). On those systems use vendor tools (if provided) or TACC **Remora**, not `nvidia-smi`. This is only one of many ways to monitor the jobs resource usage from this point on. See [https://docs.tacc.utexas.edu](https://docs.tacc.utexas.edu)

This Vista `gh-dev` job is on an NVIDIA card (GH200 / H200).

---



## 9. Leave the compute node (back to login)

**Windows** (on compute node):

```bash
exit
```

**Linux** (on compute node):

```bash
exit
```

Or Ctrl+D on either OS. You should see `login1.vista$` again. The **batch job keeps running** if it has not finished.

`Connection to $NODE_ID closed by remote host` means the **compute node** dropped you, usually because the job ended (`CG`). That is normal.

**Do not** `exit` from an `idev` session if you still want that interactive job; `exit` there **ends the job**. This guide uses `sbatch`, so `exit` after `ssh NODE` is safe.

To leave Vista entirely:

**Windows** (on login node):

```bash
exit
```

**Linux** (on login node):

```bash
exit
```

That closes terminal A’s SSH. You are back in PowerShell or your Linux terminal.

---



## 10. After the job / quotas

On the login node (SSH again if you already `exit`’d).

**Windows** (on Vista):

```bash
squeue -u $USER
cat ~/gpu_matmul.oJOBID
cat ~/gpu_matmul.eJOBID
sacct -j JOBID --format=JobID,State,ExitCode,Elapsed,Timelimit,NodeList
/usr/local/etc/taccinfo
```

**Linux** (on Vista):

```bash
squeue -u $USER
cat ~/gpu_matmul.oJOBID
cat ~/gpu_matmul.eJOBID
sacct -j JOBID --format=JobID,State,ExitCode,Elapsed,Timelimit,NodeList
/usr/local/etc/taccinfo
```

`taccinfo` is the endorsed live view of **SU balance** and **disk quotas**. Portal numbers can lag.

SUs ≈ `(# nodes) × max(runtime hours, 0.25) × queue rate`. `gh-dev` is **1 SU per node-hour**, with a **15-minute minimum**, so for this guide it is unlikely to see any changes to the amount of SU's you have remaining.

Copy anything you must keep off `$SCRATCH` before a 10-day no access period.

To pull logs **back to your computer** (terminal B, job finished):

**Windows:**

```powershell
scp -o MACs=hmac-sha2-512 YOUR_TACC_USERNAME@vista.tacc.utexas.edu:~/gpu_matmul.oJOBID .
scp -o MACs=hmac-sha2-512 YOUR_TACC_USERNAME@vista.tacc.utexas.edu:~/gpu_matmul.eJOBID .
```

**Linux:**

```bash
scp YOUR_TACC_USERNAME@vista.tacc.utexas.edu:~/gpu_matmul.oJOBID .
scp YOUR_TACC_USERNAME@vista.tacc.utexas.edu:~/gpu_matmul.eJOBID .
```

---



## Command Sheet


| Step                                         | Windows                                                                                                         | Linux                                                                                     |
| -------------------------------------------- | --------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------- |
| SSH to Vista (your PC)                       | `ssh -m hmac-sha2-512 USER@vista.tacc.utexas.edu`                                                               | `ssh USER@vista.tacc.utexas.edu`                                                          |
| Copy job files (your PC, **other terminal**) | `scp -o MACs=hmac-sha2-512 jobs\vista_gh_dev_gpu_matmul.slurm jobs\gpu_matmul.py USER@vista.tacc.utexas.edu:~/` | `scp jobs/vista_gh_dev_gpu_matmul.slurm jobs/gpu_matmul.py USER@vista.tacc.utexas.edu:~/` |
| On login node                                | `taccinfo`, `sbatch`, `squeue`, `showq`, `qlimits`, `tail -f ~/gpu_matmul.oJOBID`, `sacct`                      | Same bash                                                                                 |
| On compute node (`ST=R`)                     | `top`, `nvidia-smi`, `watch -n 1 nvidia-smi`, `exit`                                                            | Same bash                                                                                 |


---



## Other

- Remote Desktop is **not** required. See [https://docs.tacc.utexas.edu](https://docs.tacc.utexas.edu) for more on remote desktop.
- `python3 gpu_matmul.py` on **login** → STRICTLY against TACC policy; use `sbatch` or `idev`. Once again do not run scripts on a login node, always queue the job.

## Other Allocations

- `lonestar6 = ssh USER@ls6.tacc.utexas.edu` + hmac -sha2 for windows
- `stampede3 = ssh USER@stampede3.tacc.utexas.edu` + hmac -sha2 for windows
- `corral = ssh USER@data.tacc.utexas.edu`+ hmac -sha2 for windows  
  
More detail: [https://docs.tacc.utexas.edu/hpc/vista/](https://docs.tacc.utexas.edu/hpc/vista/) and [https://docs.tacc.utexas.edu/hpc/vista/jobmanagement/](https://docs.tacc.utexas.edu/hpc/vista/jobmanagement/)

