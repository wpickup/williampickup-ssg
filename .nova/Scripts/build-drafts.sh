#!/bin/bash
set -e
source "$( dirname "${BASH_SOURCE[0]}" )/config.sh"

exec "$PROJECT_DIR/deploy.sh" --drafts
