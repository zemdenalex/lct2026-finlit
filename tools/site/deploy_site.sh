#!/bin/sh
# Build and upload the team site to finni.archifex.space (static files, nginx serves them).
# The secret key lives only in the server's nginx config and in local project memory
# (finni-site-key), never in the repository. First-time setup: see tools/site/nginx-finni.conf.
set -e
HOST=root@archifex.space
cd "$(dirname "$0")/../.."
python tools/site/site_build.py
ssh $HOST 'mkdir -p /opt/finni-site.new'
tar czf - -C site-build . | ssh $HOST 'rm -rf /opt/finni-site.new/* && tar xzf - -C /opt/finni-site.new && rm -rf /opt/finni-site.old && { [ -d /opt/finni-site ] && mv /opt/finni-site /opt/finni-site.old || true; } && mv /opt/finni-site.new /opt/finni-site && chmod -R a+rX /opt/finni-site && echo "deployed: $(find /opt/finni-site -type f | wc -l) files"'
