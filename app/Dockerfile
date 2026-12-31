# This Dockerfile lives in the forked website repository:
# https://github.com/DevDRavi/beginner-html-site-styled
# A copy is kept here so the whole pipeline can be understood in one place.

# Small nginx web server image
FROM nginx:alpine

# Copy the website (index.html, styles/, images/) into nginx's web root
COPY . /usr/share/nginx/html

# nginx listens on port 80 inside the container.
# Port 99 is applied at run time:  docker run -p 99:80 ...
EXPOSE 80
