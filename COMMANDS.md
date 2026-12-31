# Command Reference

Every command used in this project, in the order it was run, with a short explanation.

**Where to run a command** (check the prompt first):

| Prompt looks like | Machine |
|---|---|
| `PS C:\Users\...>` | My Windows laptop (PowerShell) |
| `ubuntu@ip-172-31-6-146` | jenkins-master |
| `ubuntu@ip-172-31-5-11` / `...-9-225` | agent-1 / agent-2 |

Placeholders: `<MASTER_PUBLIC_IP>`, `<MASTER_PRIVATE_IP>`, `<AGENT1_PRIVATE_IP>`, `<AGENT2_PRIVATE_IP>`, `<AGENT1_PUBLIC_IP>`.

---

## 1. AWS setup (console)

| Step | What | Why |
|---|---|---|
| Security group `devops-assignment-sg` | Inbound: SSH 22 (My IP), TCP 8080 (0.0.0.0/0), TCP 99 (0.0.0.0/0). After creating it, add All traffic with source = the same group | 22 for login and Ansible, 8080 for Jenkins UI and webhook, 99 for the website, same-group rule so the machines can talk over private IPs |
| Key pair `devops-key` (.pem) | Create, download once | Used for the first login to every machine |
| 3 instances | Ubuntu Server LTS, master `t3.small`, agents `t3.micro`, 8 GiB, public IP enabled, existing security group | Jenkins needs about 2 GiB RAM, agents are lighter |

---

## 2. Laptop: log in to the master

```powershell
cd $HOME\Downloads
```
Go to the folder where `devops-key.pem` is saved.

```powershell
icacls.exe devops-key.pem /reset
icacls.exe devops-key.pem /grant:r "$($env:USERNAME):(R)"
icacls.exe devops-key.pem /inheritance:r
```
Windows replacement for `chmod 400`. SSH refuses a key file that other users can read. These three commands reset the permissions and give read access to the current user only.

```powershell
ssh -i "devops-key.pem" ubuntu@<MASTER_PUBLIC_IP>
```
Logs in as user `ubuntu` using the key. Type `yes` the first time to trust the server.

**Error guide**

| Error | Meaning |
|---|---|
| `Connection timed out` | Network problem: security group does not allow your current IP, or wrong IP |
| `Permission denied (publickey)` | Reached the server, but wrong key or wrong username |
| `UNPROTECTED PRIVATE KEY FILE` | Key file permissions are too open (run the `icacls` commands) |

---

## 3. Master: install Ansible

```bash
sudo apt update
```
Refreshes the list of available packages.

```bash
sudo apt install -y software-properties-common
sudo apt install -y ansible
```
Installs Ansible. `-y` answers "yes" to all prompts.

```bash
ansible --version
```
Confirms the installation (ansible core 2.20.1 in this project).

---

## 4. Master to agents: SSH key trust

Ansible connects to the agents over SSH, so the master needs its own key that the agents trust.

**On the master**

```bash
ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519 -N ""
```
Creates a key pair. `-t ed25519` is a modern key type, `-f` is the file name, `-N ""` means no passphrase (needed for automation).

```bash
cat ~/.ssh/id_ed25519.pub
```
Prints the **public** key (one line starting with `ssh-ed25519`). Copy it. The public key is safe to share. The file without `.pub` is the private key and must never be shared.

**On the laptop, for each agent** (agents only trust the `.pem` key at this point)

```powershell
ssh -i "devops-key.pem" ubuntu@<AGENT_PUBLIC_IP>
```

**Inside the agent**

```bash
echo "<PASTE_MASTER_PUBLIC_KEY_HERE>" >> ~/.ssh/authorized_keys
```
Appends the master's public key. Use `>>` (append). A single `>` would overwrite the file and lock you out.

```bash
tail -n 2 ~/.ssh/authorized_keys
hostname -I
exit
```
`tail` shows the last two lines so you can check the key was added. `hostname -I` prints the private IP (first value). Write it down for the inventory.

**Test from the master** (use the agent's private IP)

```bash
ssh -o ConnectTimeout=10 ubuntu@<AGENT1_PRIVATE_IP>
```
Should log in without the `.pem` file. `-o ConnectTimeout=10` stops waiting after 10 seconds instead of hanging.

| Result | Meaning |
|---|---|
| Hangs / times out | Network blocked: check the "same security group" inbound rule |
| `Permission denied (publickey)` | Network fine, the public key was not added correctly |

---

## 5. Master: Ansible inventory and test

```bash
mkdir -p ~/ansible-project && cd ~/ansible-project
nano inventory.ini
```
Create the project folder and the inventory (see `ansible/inventory.ini.example`). Groups: `[master]` (connection `local`) and `[agents]`. Private IPs are used because they do not change when an instance is stopped and started.

```bash
nano ansible.cfg
```
Content: see `ansible/ansible.cfg` (default inventory, no host key prompt).

```bash
ansible all -i inventory.ini -m ping
```
Ansible's `ping` module (not ICMP). It logs in over SSH and checks that Python works. All three hosts must return `SUCCESS` and `"ping": "pong"`.

---

## 6. Master: run the playbooks

```bash
ansible-playbook java.yml
```
Installs Java 21 on all machines. Look at `PLAY RECAP`: `failed=0` and `unreachable=0` mean success. `changed=2` means two tasks changed something. Running it again shows `changed=0` (idempotent).

```bash
ansible all -a "java -version"
```
Ad-hoc command: runs `java -version` on every machine.

```bash
ansible-playbook jenkins.yml
sudo systemctl status jenkins
```
Installs and starts Jenkins on the master. `systemctl status` should show `active (running)` (press `q` to leave).

```bash
ansible-playbook docker.yml
ansible agents -a "docker --version"
df -h /
```
Installs Docker on the agents and checks the version. `df -h /` shows free disk space.

---

## 7. Jenkins first-time setup (browser + master)

```bash
sudo cat /var/lib/jenkins/secrets/initialAdminPassword
```
Prints the first-time unlock password. Open `http://<MASTER_PUBLIC_IP>:8080`, paste it, choose **Install suggested plugins**, create the admin user. **Write the username and password down.** This file is deleted after the wizard finishes.

**Add the SSH credential** (Manage Jenkins -> Credentials -> System -> Global -> Add Credentials):

| Field | Value |
|---|---|
| Kind | SSH Username with private key |
| ID | `agent-ssh-key` |
| Username | `ubuntu` |
| Private Key | Enter directly: paste the output of `cat ~/.ssh/id_ed25519` on the master (include the BEGIN and END lines) |

Jenkins runs as the `jenkins` user, so it cannot use the `ubuntu` user's key file. It needs the key stored as a credential. **Never screenshot or share this key.**

**Add each agent** (Manage Jenkins -> Nodes -> New Node -> Permanent Agent):

| Field | agent-1 | agent-2 |
|---|---|---|
| Number of executors | 1 | 1 |
| Remote root directory | `/home/ubuntu/jenkins` | `/home/ubuntu/jenkins` |
| Labels | `agent-1 docker` | `agent-2 docker` |
| Usage | Only build jobs with label expressions matching this node | same |
| Launch method | Launch agents via SSH | same |
| Host | `<AGENT1_PRIVATE_IP>` | `<AGENT2_PRIVATE_IP>` |
| Credentials | `ubuntu (Master to agents SSH)` | same |
| Host Key Verification | Non verifying (private network) | same |

Select **Launch method first**, because the form can reset after a validation error.

**Free Temp Space threshold** (Manage Jenkins -> Nodes -> Configure Monitors): set to `100MiB`. Small instances have a small `/tmp`, and Jenkins takes a node offline below 1 GiB by default.

**Verify an agent from the master**

```bash
sudo cat /var/lib/jenkins/nodes/agent-1/config.xml
sudo tail -30 /var/lib/jenkins/logs/slaves/agent-1/slave.log
```
The first shows how the node was saved (look for `SSHLauncher`, the host and the label). The second shows the connection log; the last line should be `Agent successfully connected and online`.

---

## 8. GitHub repository and Dockerfile

1. Fork `https://github.com/mdn/beginner-html-site-styled`.
2. In the fork: **Add file -> Create new file** -> name `Dockerfile` (see `app/Dockerfile`) -> commit to `main`.

```dockerfile
FROM nginx:alpine
COPY . /usr/share/nginx/html
EXPOSE 80
```

| Line | Meaning |
|---|---|
| `FROM nginx:alpine` | Start from a small nginx web server image |
| `COPY . /usr/share/nginx/html` | Copy the website into nginx's web folder |
| `EXPOSE 80` | nginx listens on port 80 inside the container |

---

## 9. Manual test on agent-1 (before creating the Jenkins job)

```bash
ssh ubuntu@<AGENT1_PRIVATE_IP>        # from the master
git clone https://github.com/DevDRavi/beginner-html-site-styled.git
cd beginner-html-site-styled
ls
```
`ls` must show `Dockerfile` and `index.html`.

```bash
docker build -t mysite-test .
```
Builds an image named `mysite-test` from the Dockerfile in the current folder (`.`).

```bash
docker run -d -p 99:80 --name mysite-test mysite-test
docker ps
```
Starts the container.

| Part | Meaning |
|---|---|
| `-d` | Run in the background |
| `-p 99:80` | Server port **99** -> container port **80** |
| `--name mysite-test` | Container name |
| last `mysite-test` | Image to use |

`docker ps` must show `0.0.0.0:99->80/tcp`. Open `http://<AGENT1_PUBLIC_IP>:99` in the browser.

```bash
docker rm -f mysite-test
docker rmi mysite-test
exit
```
Clean up, so port 99 is free for the Jenkins job.

---

## 10. Jenkins job `html-site-deploy`

New Item -> Freestyle project:

| Section | Setting |
|---|---|
| General | Restrict where this project can be run: `agent-1` |
| Source Code Management | Git, URL `https://github.com/DevDRavi/beginner-html-site-styled.git`, branch `*/main` |
| Build Triggers | GitHub hook trigger for GITScm polling |
| Build Steps | Execute shell (below) |

```bash
docker build -t html-site:latest .
docker rm -f html-site || true
docker run -d -p 99:80 --name html-site html-site:latest
docker ps --filter name=html-site
```

| Line | Meaning |
|---|---|
| `docker build -t html-site:latest .` | Build the image from the Dockerfile |
| `docker rm -f html-site \|\| true` | Remove the old container; `\|\| true` ignores the error on the first run |
| `docker run -d -p 99:80 --name html-site html-site:latest` | Start the new container on port 99 |
| `docker ps --filter name=html-site` | Show the container in the build log |

Click **Build Now**, open **Console Output**. It must end with `Finished: SUCCESS`.

**Check that the trigger was saved**

```bash
sudo grep -A3 "<triggers>" /var/lib/jenkins/jobs/html-site-deploy/config.xml
```
Should contain `GitHubPushTrigger`.

---

## 11. GitHub webhook

Repository -> Settings -> Webhooks -> Add webhook:

| Field | Value |
|---|---|
| Payload URL | `http://<MASTER_PUBLIC_IP>:8080/github-webhook/` (the final `/` is required) |
| Content type | `application/json` |
| Events | Just the push event |

A green tick means GitHub reached Jenkins (port 8080 is open). Test: edit `index.html` in GitHub and commit. A new build starts by itself, its page shows **Started by GitHub push**, and after a hard refresh (Ctrl+F5) `http://<AGENT1_PUBLIC_IP>:99` shows the change.

---

## 12. Troubleshooting commands

```bash
sudo systemctl status jenkins
```
Is Jenkins running?

```bash
sudo journalctl -u jenkins --no-pager -n 100 | grep -E "WARNING|Exception|Caused by" | tail -15
```
Shows the latest Jenkins errors. When a page shows "Oops" with a Logging ID, search the log for that ID:

```bash
sudo journalctl -u jenkins --no-pager | grep -A 25 "<LOGGING_ID>" | head -60
```
Read the exception name and the line after it; ignore the long `at org.eclipse...` stack lines.

```bash
sudo grep -E "useSecurity|securityRealm|authorizationStrategy" /var/lib/jenkins/config.xml
```
Shows the current security settings.

**Backup before touching security settings** (this saved the project once):

```bash
sudo cp /var/lib/jenkins/config.xml /var/lib/jenkins/config.xml.bak
```

**Restore after a lock-out** (for example, security realm changed to "None"):

```bash
sudo systemctl stop jenkins
sudo cp /var/lib/jenkins/config.xml /var/lib/jenkins/config.xml.broken
sudo cp /var/lib/jenkins/config.xml.bak /var/lib/jenkins/config.xml
sudo systemctl start jenkins
```
Rule: do not change the Security page unless needed, and take the backup first.

| Symptom | Likely cause | Check |
|---|---|---|
| SSH `Connection timed out` | Your IP changed, SSH rule uses My IP | Update the rule in the security group |
| Master to agent SSH hangs | Missing same-group rule | Add All traffic from the same security group |
| Agent offline | Launch method / credential / Java | Node log, `ansible agents -a "java -version"` |
| Docker `permission denied` in a job | docker group not applied to the running agent session | Disconnect and relaunch the agent |
| Build: "Couldn't find any revision to build" | Wrong branch name | Branch specifier `*/main` |
| Website not opening on port 99 | Rule for 99 missing or container not running | Security group, `docker ps` on agent-1 |
| Webhook red cross | Wrong URL, port 8080 closed, or Jenkins unreachable | Webhook -> Recent Deliveries -> Response |

---

## 13. Cost and clean-up

- **Stop** (do not terminate) the instances when you are not working: EC2 Console -> Instance state -> Stop.
- After stop/start the **public IPs change**. Update: the GitHub webhook URL, Jenkins URL (Manage Jenkins -> System), the browser link for the website, and the SSH rule ("My IP"). Private IPs and the Ansible inventory stay the same.
- The container does not start automatically after a reboot. Run the Jenkins job again, or add `--restart unless-stopped` to `docker run`.
- Free disk on an agent if it fills up: `docker system prune -f`.
