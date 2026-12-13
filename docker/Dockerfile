FROM python:3.11-slim

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
        openssh-server \
        sudo \
        git \
        findutils \
    && rm -rf /var/lib/apt/lists/* \
    && pip install --no-cache-dir flask==3.0.3

RUN mkdir -p /srv/public/legacy-admin /app/templates

COPY docker/app/app.py /app/app.py
COPY docker/app/templates/ /app/templates/
COPY docker/generate_flags.py /opt/generate_flags.py
COPY docker/public-seed/legacy-admin/backup.php.bak /srv/public/legacy-admin/backup.php.bak
COPY docker/public-seed/DEPLOY_NOTES.txt /srv/public-seed-deploy-notes.txt
COPY docker/entrypoint.sh /opt/entrypoint.sh
RUN chmod +x /opt/entrypoint.sh

EXPOSE 5000 22

ENTRYPOINT ["/opt/entrypoint.sh"]
