# CI/CD Pipeline on AWS using Ansible, Jenkins, Docker and GitHub Webhook

A small but complete DevOps project. Three AWS EC2 machines are configured **only with Ansible**
(no manual installs). Jenkins runs on one machine, the other two work as Jenkins agents.
When code is pushed to GitHub, Jenkins builds a Docker image and runs the website in a container on **port 99**, automatically.

> Website repository (forked): https://github.com/DevDRavi/beginner-html-site-styled

## Architecture

![Architecture](docs/architecture.png)

**Flow in one line:** `git push` -> GitHub webhook -> Jenkins (master) -> job runs on agent-1 -> `docker build` -> `docker run -p 99:80` -> website live on port 99.

## What this project demonstrates

| Skill | Where it is shown |
|---|---|
| AWS networking: public vs private IP, security groups, key pairs | 3 EC2 instances, one security group (22, 8080, 99 and same-group traffic) |
| Configuration management | Ansible inventory and playbooks install Java, Jenkins and Docker |
| SSH key authentication | Master gets its own key and is trusted by both agents |
| Jenkins administration | Dashboard, credentials, two SSH agents with labels |
| Docker | Dockerfile (nginx:alpine), image build, port mapping 99:80 |
| CI/CD | Freestyle job + GitHub webhook trigger, automatic redeploy on every push |
| Troubleshooting | See the "Problems I faced" table below |

## Repository structure

```
.
├── README.md                 <- you are here (overview)
├── COMMANDS.md               <- every command used, with explanation, in order
├── .gitignore                <- keeps keys and real inventory out of Git
├── ansible/
│   ├── ansible.cfg           <- default inventory, no host-key prompt
│   ├── inventory.ini.example <- template for the machine list (copy to inventory.ini)
│   ├── java.yml              <- Java 21 on all machines
│   ├── jenkins.yml           <- Jenkins on the master
│   └── docker.yml            <- Docker on the agents
├── app/
│   └── Dockerfile            <- containerises the website (copy; real one is in the forked repo)
├── jenkins/
│   └── build-step.sh         <- the "Execute shell" step of the Jenkins job
└── docs/
    ├── architecture.png      <- architecture diagram
    └── screenshots/          <- proof screenshots of every step
```

## Machines

| Name | Role | Software (installed by Ansible) | Ports used |
|---|---|---|---|
| jenkins-master | Jenkins controller + Ansible control node | Java 21, Jenkins | 8080 (UI, webhook), 22 |
| agent-1 | Jenkins agent, runs the job and the website container | Java 21, Docker | 22, 99 (website) |
| agent-2 | Jenkins agent | Java 21, Docker | 22 |

## Security group (firewall) rules

| Type | Port | Source | Why |
|---|---|---|---|
| SSH | 22 | My IP | Admin login from my laptop only |
| Custom TCP | 8080 | 0.0.0.0/0 | Jenkins dashboard and GitHub webhook |
| Custom TCP | 99 | 0.0.0.0/0 | The website |
| All traffic | all | the same security group | Master and agents talk over private IPs |

## How to reproduce (short version)

Full commands with explanations are in **[COMMANDS.md](COMMANDS.md)**.

1. Create the security group, key pair and 3 Ubuntu EC2 instances (master `t3.small`, agents `t3.micro`).
2. SSH into the master, install Ansible.
3. Generate an SSH key on the master and add its public key to both agents.
4. Create `ansible/inventory.ini` from the example, run `ansible all -m ping`.
5. Run `java.yml`, `jenkins.yml`, `docker.yml`.
6. Open `http://<master-public-ip>:8080`, finish the setup wizard, add the SSH credential, add both agents.
7. Fork the website repo and add the Dockerfile.
8. Create the Jenkins job using `jenkins/build-step.sh`, restricted to the label `agent-1`, branch `*/main`.
9. Add the GitHub webhook `http://<master-public-ip>:8080/github-webhook/` (push event) and enable "GitHub hook trigger for GITScm polling".
10. Push a change and watch Jenkins build and redeploy automatically.

## Problems I faced and how I solved them

| Problem | Cause | Fix |
|---|---|---|
| SSH `Connection timed out` the next day | Security group allowed only "My IP", my network IP had changed | Edited the SSH rule and selected My IP again |
| Master could not SSH to agents (command hung) | No rule for traffic between the instances | Added inbound rule: All traffic, source = same security group |
| Built-In Node went offline | `/tmp` (about 952 MiB) was below Jenkins' 1 GiB temp-space threshold | Lowered "Free Temp Space" threshold to 100 MiB |
| Agent saved with wrong launch method | Form reset after a validation error, default JNLP launcher was saved | Re-opened the node and selected "Launch agents via SSH" |
| Locked out of Jenkins | Security realm was changed to "None" while security was on | Restored the backed-up `config.xml` |
| Build failed: "Couldn't find any revision to build" | Job looked for branch `master`, repo uses `main` | Branch specifier set to `*/main` |

## Security notes

- No private keys, passwords or tokens are stored in this repository (`.gitignore` blocks `*.pem` and SSH keys).
- Port 8080 and 99 are open to the internet for this learning project. In production, put Jenkins behind HTTPS and restrict access.
- Instances were stopped after the project to avoid cost. Public IPs change after stop/start; private IPs do not.

## Author

Ravi Kumar ([@DevDRavi](https://github.com/DevDRavi))
