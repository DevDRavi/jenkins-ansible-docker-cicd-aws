#!/bin/sh
# Content of the Jenkins job "html-site-deploy" -> Build Steps -> Execute shell
# The job runs on agent-1 (label restriction) and the workspace already contains the repo (Git checkout).

# 1. Build the image from the Dockerfile
docker build -t html-site:latest .

# 2. Remove the old container if it exists (otherwise port 99 is busy).
#    "|| true" ignores the error on the very first run when no container exists yet.
docker rm -f html-site || true

# 3. Start the new container: server port 99 -> container port 80
docker run -d -p 99:80 --name html-site html-site:latest

# 4. Show the running container in the console log (useful as proof)
docker ps --filter name=html-site
