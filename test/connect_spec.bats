#!/usr/bin/env bats

# Basic start-up and connection smoke tests
# Adapted from https://github.com/eeditiones/jinks/blob/main/test/01-smoke.bats

@test "container jvm responds from client" {
  run docker exec exist java -version
  [ "$status" -eq 0 ]
}

@test "container can be reached via http" {
  result=$(curl -Is http://127.0.0.1:8080/ | grep -o 'Jetty')
  [ "$result" == 'Jetty' ]
}

@test "container reports healthy to docker" {
  # The image probe runs on a 30s interval. Give a healthy container time
  # to report that, then fail with the status line.
  for _ in $(seq 1 30); do
    result=$(docker ps | grep -c '(healthy)' || true)
    if [ "$result" -eq 1 ]; then
      return 0
    fi
    sleep 2
  done
  docker ps
  return 1
}

@test "logs show clean start" {
  result=$(docker logs exist | grep -o 'Server has started')
  [ "$result" == 'Server has started' ]
}

# Make sure the package has been deployed. This Dockerfile installs at
# build time (exec-form client boot), so the runtime boot correctly logs
# "already installed" rather than "Deploying package" - at least one of
# either line is valid evidence of deployment, not exactly one:
# AutoDeploymentTrigger's scan has been observed logging the same
# package's "already installed" line twice in a single boot.
@test "logs show package deployment" {
  result=$(docker logs exist | grep -cF -e "Deploying package https://betamasaheft.eu/betmasweb/" -e "Application package https://betamasaheft.eu/betmasweb/ already installed")
  [ "$result" -ge 1 ]
}

@test "logs are error free" {
  result=$(docker logs exist | grep -ow -c 'ERROR' || true)
  [ "$result" -eq 0 ]
}

@test "no fatalities in logs" {
  result=$(docker logs exist | grep -ow -c 'FATAL' || true)
  [ "$result" -eq 0 ]
}

# Check for cgroup config warning
@test "check logs for cgroup file warning" {
  result=$(docker logs exist | grep -ow -c 'Unable to open cgroup memory limit file' || true)
  [ "$result" -eq 0 ]
}
