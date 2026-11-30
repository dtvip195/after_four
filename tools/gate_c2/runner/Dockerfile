# syntax=docker/dockerfile:1.7
# BUILD REQUIRES SEPARATE AUTHORIZATION B. This file does not grant it.
FROM after-four-b2-topology-c-runner@sha256:51840070159d7b028ff26020879fd55a2a516f0729127e4c27b863899c57769f

USER root
WORKDIR /opt/after-four

RUN find /opt/after-four/backend -mindepth 1 -depth -delete \
 && find /opt/after-four/coordinator -mindepth 1 -depth -delete

COPY --chown=10001:10001 backend/ /opt/after-four/backend/
COPY --chown=10001:10001 tools/gate_c2/lib/ /usr/local/lib/
COPY --chown=10001:10001 tools/gate_c2/bin/after-four-gate-c2-runner /usr/local/bin/after-four-gate-c2-runner
COPY --chown=10001:10001 tools/gate_c2/test/ /opt/after-four/test/

RUN chmod 0555 /usr/local/bin/after-four-gate-c2-runner \
 && /usr/local/bin/after-four-gate-c2-runner self-check \
 && cd /opt/after-four/backend \
 && bundle check \
 && ruby -I/opt/after-four/test \
      -e 'Dir["/opt/after-four/test/*_test.rb"].sort.each { |file| require file }' \
 && find /opt/after-four -type d -exec chmod 0555 {} + \
 && find /opt/after-four -type f -exec chmod 0444 {} + \
 && find /usr/local/lib/after_four -type d -exec chmod 0555 {} + \
 && find /usr/local/lib/after_four -type f -exec chmod 0444 {} +

LABEL org.opencontainers.image.title="AFTER FOUR Gate C2 successor runner" \
      org.opencontainers.image.version="successor-remediation-1" \
      org.opencontainers.image.revision="PREPARED_NOT_BUILT_NOT_AUTHORIZED" \
      after-four.gate-c2.authority="BUILD_REQUIRES_AUTHORIZATION_B"

USER 10001:10001
WORKDIR /opt/after-four/backend
ENTRYPOINT ["/usr/local/bin/after-four-gate-c2-runner"]
CMD ["validate-package"]
