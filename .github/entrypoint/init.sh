#!/usr/bin/env bash
# Structure: Cell Types – Modulo 6
# https://www.hexspin.com/proof-of-confinement/

hr='------------------------------------------------------------------------------'

freqtrade_total_profit() {
  local PORT="$1"
  local MODE="$2"
  local CONTAINER="mydb"
  local USER="YourUsername"
  local PASS="YourPassword"
  local CONFIG="/home/runner/data_$2/config.json"
  
  docker exec mydb bash -c "jq '.telegram.enabled = false' '$CONFIG' > /tmp/c && mv /tmp/c '$CONFIG'"
  docker exec mydb supervisorctl start "freqtrade_$MODE" && sleep 120

  # Get open profit
  local OPEN
  OPEN=$(curl -s -u "$USER:$PASS" \
    "http://172.17.0.1:${PORT}/api/v1/status" \
    | jq '[.[].profit_abs // 0] | add // 0 | round')
  
  # Get close profit
  local CLOSE
  CLOSE=$(curl -s -u "$USER:$PASS" \
    "http://172.17.0.1:${PORT}/api/v1/performance" \
    | jq '[.[].profit_abs // 0] | add // 0 | round')

  # Calculate and set as global variable
  declare -g DAYS TOTAL
  TOTAL=$(echo "$OPEN + $CLOSE" | bc -l)
  DAYS=$(curl -s -u "$USER:$PASS" \
    "http://172.17.0.1:${PORT}/api/v1/health" \
    | jq -r '((now - .bot_start_ts) / 86400 * 100 | floor) / 100')

  echo "Port      : $PORT ($MODE)"
  echo "Running   : $DAYS days"
  echo "Open PnL  : $OPEN IDR"
  echo "Close PnL : $CLOSE IDR"
  echo "------------------------"
  echo "TOTAL     : $TOTAL IDR"

  docker exec mydb supervisorctl stop "freqtrade_$MODE" && sleep 10
  docker exec mydb bash -c "jq '.telegram.enabled = true' '$CONFIG' > /tmp/c && mv /tmp/c '$CONFIG'"
}

set_config() {
  echo -e "\n$hr\nCONFIG\n$hr"
  cat /home/runner/work/_actions/eq19/eq19/v2/.github/templates/jekyll_config.yml > $RUNNER_TEMP/_config.yml
  export PATH=/home/runner/work/_actions/eq19/eq19/v2/.github/entrypoint:$PATH && bash artifact.sh

  cat $RUNNER_TEMP/orgs.json > $1/user_data/ft_client/test_client/results/orgs.json
  gh variable set JEKYLL_CONFIG --body "$(cat $RUNNER_TEMP/_config.yml)"

  PARAMS_DRY=$(curl -s -H "Authorization: token $GH_TOKEN" -H "Accept: application/vnd.github.v3+json" \
    "https://api.github.com/repos/${GITHUB_REPOSITORY}/actions/variables/PARAMS_DRY" | jq -r '.value')
  PARAMS_LIVE=$(curl -s -H "Authorization: token $GH_TOKEN" -H "Accept: application/vnd.github.v3+json" \
    "https://api.github.com/repos/${GITHUB_REPOSITORY}/actions/variables/PARAMS_LIVE" | jq -r '.value')
  PARAMS_JSON=$(curl -s -H "Authorization: token $GH_TOKEN" -H "Accept: application/vnd.github.v3+json" \
    "https://api.github.com/repos/${GITHUB_REPOSITORY}/actions/variables/PARAMS_JSON" | jq -r '.value')
  echo "${PARAMS_JSON}" | jq '.' > $1/user_data/strategies/fibbo.json

  if jq empty < $1/user_data/strategies/fibbo.json; then
    echo -e "\n$hr\nPARAMETERS\n$hr"
    cat $1/user_data/strategies/fibbo.json
    gh variable set PARAMS_DRY --repo ${TARGET_REPOSITORY} --body "${PARAMS_DRY}"
    gh variable set PARAMS_LIVE --repo ${TARGET_REPOSITORY} --body "${PARAMS_LIVE}"
    gh variable set PARAMS_JSON --repo ${TARGET_REPOSITORY} --body "${PARAMS_JSON}"
    gh variable set REMOVE_REPOSITORY --repo ${TARGET_REPOSITORY} --body "${GITHUB_REPOSITORY}"
    gh variable set HYPEROPT --repo ${TARGET_REPOSITORY} --body "$(gh variable get HYPEROPT)"
    gh variable set FREQAIMODEL --repo ${TARGET_REPOSITORY} --body "$(gh variable get FREQAIMODEL)"
  else
    echo "Invalid JSON"
  fi

  echo -e "\n$hr\nENVIRONTMENT\n$hr" && printenv | sort
}

cancelling() {
  # Rerun to take the latest update.
  gh workflow run "main.yml" --raw-field "RUN_MODE=$RUN_MODE" --raw-field "REMOVE_RUNNER=$REMOVE_RUNNER" \
    --raw-field "REDUCE_EPOCH=$REDUCE_EPOCH" --raw-field "BYPASS_LEXERING=$BYPASS_LEXERING"

  # Sleep briefly to ensure the cancellation goes through before the step finishes
  echo "Canceling the current workflow..."
  gh run cancel $GITHUB_RUN_ID --repo "$REPO_NAME"
  sleep 10 
  exit 0
}

git config --global user.name "${GITHUB_ACTOR}"
git config --global user.email "${GITHUB_ACTOR}@users.noreply.github.com"
git config --global --add safe.directory "${GITHUB_WORKSPACE}"
[[ "$RUNNER_OS" == "Windows" ]] && YQ=$(choco install yq)
[[ "$RUNNER_OS" == "Windows" ]] && git config --global core.safecrlf false
       
git config --global credential.helper store
echo "https://${GITHUB_ACTOR}:${GH_TOKEN}@github.com" > ~/.git-credentials

export MAP_BRANCH=$(curl -s -H "Authorization: token $GH_TOKEN" \
  https://api.github.com/repos/eq19/maps | jq -r .default_branch)
export DEFAULT_BRANCH=$(curl -s -H "Authorization: token $GH_TOKEN" \
  https://api.github.com/repos/$GITHUB_REPOSITORY | jq -r .default_branch)
export RERUN_RUNNER=$(curl -s -H "Authorization: token $GH_TOKEN" -H "Accept: application/vnd.github.v3+json" \
  "https://api.github.com/repos/${GITHUB_REPOSITORY}/actions/variables/RERUN_RUNNER" | jq -r '.value')
export SOURCE_REPOSITORY=$(curl -s -H "Authorization: token $GH_TOKEN" -H "Accept: application/vnd.github.v3+json" \
  "https://api.github.com/repos/${GITHUB_REPOSITORY}/actions/variables/SOURCE_REPOSITORY" | jq -r '.value')
export TARGET_REPOSITORY=$(curl -s -H "Authorization: token $GH_TOKEN" -H "Accept: application/vnd.github.v3+json" \
  "https://api.github.com/repos/${GITHUB_REPOSITORY}/actions/variables/TARGET_REPOSITORY" | jq -r '.value')

if [[ "${BYPASS_LEXERING}" == "false" ]]; then
  export FREQAIMODEL_DRY=""
  export FREQAIMODEL_LIVE=""
else
  export FREQAIMODEL_DRY=$(curl -s -H "Authorization: token $GH_TOKEN" -H "Accept: application/vnd.github.v3+json" \
    "https://api.github.com/repos/${GITHUB_REPOSITORY}/actions/variables/FREQAIMODEL" | jq -r '.value')
  export FREQAIMODEL_LIVE=$(curl -s -H "Authorization: token $GH_TOKEN" -H "Accept: application/vnd.github.v3+json" \
    "https://api.github.com/repos/${GITHUB_REPOSITORY}/actions/variables/FREQAIMODEL" | jq -r '.value')
fi

echo 'RERUN_RUNNER='${RERUN_RUNNER} >> ${GITHUB_ENV}
echo 'DEFAULT_BRANCH='${DEFAULT_BRANCH} >> ${GITHUB_ENV}
echo 'TARGET_REPOSITORY='${TARGET_REPOSITORY} >> ${GITHUB_ENV}

TARGET_REPO="https://${GITHUB_ACTOR}:${GH_TOKEN}@github.com/${TARGET_REPOSITORY}.git"
REMOTE_REPO="https://${GITHUB_ACTOR}:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git"

curl -fsSL "https://api.github.com/users/eq19/events/public" > events.json

# Seed RANDOM from high-resolution time so each run differs.
RANDOM=$(od -An -N4 -tu4 /dev/urandom | tr -d ' ')
RANDOM=${RANDOM:-0}
ALL_MSGS=()

while IFS=$'\t' read -r repo before head; do
  repo=${repo//$'\r'/}
  before=${before//$'\r'/}
  head=${head//$'\r'/}

  [[ -z "$repo" || -z "$before" || -z "$head" ]] && continue
  [[ "$before" =~ ^[0-9a-fA-F]{40}$ && "$head" =~ ^[0-9a-fA-F]{40}$ ]] || continue

  url="https://api.github.com/repos/${repo}/compare/${before}...${head}"
  compare_json=$(curl -fsSL "$url") || continue

  while IFS= read -r line; do
    [[ -n "$line" ]] && ALL_MSGS+=("$line")
  done < <(
    jq -r '
      .commits[]?
      | .commit.message
      | split("\n")[0]
      | select(test("update|workflows|pages-build"; "i") | not)
      | select(. != "null" and length > 0)
    ' <<< "$compare_json"
  )
done < <(
  jq -r '.[] | select(.type == "PushEvent") |
    [.repo.name, .payload.before, .payload.head] | @tsv' events.json
)

if (( ${#ALL_MSGS[@]} > 0 )); then
  idx=$(( RANDOM % ${#ALL_MSGS[@]} ))
  COMMIT="${ALL_MSGS[$idx]}"
else
  COMMIT="update by workspace"
fi

printf 'LATEST_COMMIT=%s\n' "$COMMIT" >> "$GITHUB_ENV"

if [[ "${JOBS_ID}" == "1" ]]; then

  BASE_FOLDER="/home/runner/work/_actions/eq19/eq19/v2/.github"
  if diff -qr ${GITHUB_WORKSPACE}/.github ${BASE_FOLDER} > /dev/null; then set_config $1; fi
  cd ${GITHUB_WORKSPACE} && rm -rf .github && cp -r ${BASE_FOLDER} . && chown -R "$(whoami)" .github

  git remote set-url origin ${REMOTE_REPO}        
  CLEAN_STATUS=$(git add . && git commit -m "update workflows" --quiet && git push --quiet)

  if [[ $? -eq 0 ]]; then
    cancelling
  else

    if [[ ! -f $RUNNER_TEMP/_config.yml ]]; then set_config $1; fi
    if [[ "$(yq '.repository' $RUNNER_TEMP/_config.yml)" != "$TARGET_REPOSITORY" ]]; then
      echo "$(yq '.repository' $RUNNER_TEMP/_config.yml) != $TARGET_REPOSITORY"
      cancelling
    else
      HEADER="Accept: application/vnd.github+json"
      RESPONSE=$(gh api -H "${HEADER}" repos/$TARGET_REPOSITORY/actions/runners)
      RUNNER_STATUS=$(echo "$RESPONSE" | jq -r --arg NAME "$RUNNER_TITLE" '.runners[] | select(.name == $NAME).status')

      if [[ "$RUNNER_STATUS" == "offline" ]]; then
        RUNNER_ID=$(gh api -H "${HEADER}" /repos/$TARGET_REPOSITORY/actions/runners --jq '.runners.[].id')
        gh api --method DELETE -H "${HEADER}" /repos/$TARGET_REPOSITORY/actions/runners/${RUNNER_ID}
      fi
    fi

    cd $GITHUB_WORKSPACE
    mv -f $1/pythonCode $1/user_data/ft_client/test_client/
    gcc -Wall -Wextra $1/gccCode/src/decoder.c -o $1/user_data/ft_client/test_client/float_decoder

    #Ref: https://github.com/tsoding/JelloVM
    javac -d $1/user_data/ft_client/test_client $1/javaCode/Main.java
    rm -rf .dockerignore user_data && mv -f $1/user_data .

    echo -e "\n$hr\nWORKSPACE\n$hr" && ls -al .

  fi

elif [[ "${JOBS_ID}" == "2" ]]; then

  # Get the config value and save to file.json
  curl -s -H "Authorization: token $GH_TOKEN" -H "Accept: application/vnd.github.v3+json" \
    "https://api.github.com/repos/${GITHUB_REPOSITORY}/actions/variables/ORGS_JSON" \
    | jq -r '.value' > _data/orgs.json
  curl -s -H "Authorization: token $GH_TOKEN" -H "Accept: application/vnd.github.v3+json" \
    "https://api.github.com/repos/${GITHUB_REPOSITORY}/actions/variables/JEKYLL_CONFIG" \
    | jq -r '.value' > _config.yml

  echo -e "\n$hr\nCONFIG\n$hr" && cat _config.yml
  echo -e "\n$hr\nENVIRONTMENT\n$hr" && printenv | sort
  echo -e "\n$hr\nWORKSPACE\n$hr" && ls -alR $GITHUB_WORKSPACE

  echo -e "\n$hr\nGH BRANCHES\n$hr"
  cd $RUNNER_TEMP && mkdir my-project && cd my-project && git init -q
  git remote add source "$REMOTE_REPO" && git remote add origin "$TARGET_REPO"

  # Get list of existing target branches
  existing_target_branches=$(git ls-remote --heads origin | awk -F'/' '{print $3}')

  # Fetch only gh- branches from source
  git fetch source 'refs/heads/gh-*:refs/remotes/source/gh-*'

  # Process branches
  for remote_branch in $(git branch -r | grep 'source/gh-'); do
    local_branch=${remote_branch#source/}
    
    if ! grep -q "^$local_branch$" <<< "$existing_target_branches"; then
      # New branch case
      if [[ "$local_branch" =~ ^(gh-base|gh-source|gh-pages)$ ]]; then
         git checkout -b "$local_branch" "$remote_branch" && \
         git push origin "$local_branch" && \
         echo "Successfully pushed $local_branch to target" || \
         echo "Failed to push $local_branch"
      fi
    else
      # Existing branch case
      if [[ "$local_branch" == "gh-pages" ]]; then
        git fetch origin gh-pages
        # Check if 'docs/' exists in remote
        if ! git ls-tree --name-only "origin/gh-pages" | grep -q "^docs"; then
          echo "No docs/ found - recreating gh-pages"
          # Ensure local branch exists
          if ! git show-ref --verify --quiet "refs/heads/gh-pages"; then
            git checkout -b gh-pages "$remote_branch"
          else
            git checkout gh-pages
            git reset --hard "$remote_branch"
          fi
          git push --force origin gh-pages
        fi
      fi
    fi
  done
  
elif [[ "${JOBS_ID}" == "3" ]]; then

  MODE=freqtrade_dry
  if ! docker exec mydb sh -c 'test -d /home/runner/data_dry && test -d /home/runner/data_live'; then

    # Setup freqtrade userdir for dry mode
    if ! docker exec mydb test -d "/home/runner/data_dry"; then
      docker exec mydb bash -c 'freqtrade create-userdir --userdir /home/runner/data_dry 2>/dev/null'
      docker exec mydb bash -c 'rm -rf /home/runner/data_dry/freqaimodels /home/runner/data_dry/ft_client'
      docker exec mydb bash -c 'cp -a /home/runner/user_data/freqaimodels /home/runner/data_dry/'
      docker exec mydb bash -c 'cp -a /home/runner/user_data/ft_client /home/runner/data_dry/'
    fi

    # Setup freqtrade userdir for live mode
    if ! docker exec mydb test -d "/home/runner/data_live"; then
      docker exec mydb bash -c 'freqtrade create-userdir --userdir /home/runner/data_live 2>/dev/null'
      docker exec mydb bash -c 'rm -rf /home/runner/data_live/freqaimodels /home/runner/data_live/ft_client'
      docker exec mydb bash -c 'cp -a /home/runner/user_data/freqaimodels /home/runner/data_live/'
      docker exec mydb bash -c 'cp -a /home/runner/user_data/ft_client /home/runner/data_live/'
    fi

  else

    echo -e "\n$hr\nTotal Profit Dry-run vs Live Mode\n$hr"
    freqtrade_total_profit 8081 dry
    TOTAL1=$TOTAL
    DAYS1=$DAYS

    echo -e "\n$hr\n"
    freqtrade_total_profit 8082 live
    TOTAL2=$TOTAL
    DAYS2=$DAYS

    if [[ "$RUN_MODE" != "MEC30" ]]; then

      if [ "$(echo "$TOTAL1 <= 0" | bc -l)" -eq 1 ]; then
        MODE=freqtrade_live
      elif [ "$(echo "$TOTAL1 > 0 && $TOTAL2 > $TOTAL1" | bc -l)" -eq 1 ]; then
        MODE=freqtrade_live
      fi

      echo -e "\n$hr\nFREQTRADE_MODE set to $MODE\n"
      echo "FREQTRADE_MODE=$MODE" >> "$GITHUB_ENV"
      exit 0

    fi
    
    if [ "$(echo "$TOTAL1 > 0 && $TOTAL1 > $TOTAL2" | bc -l)" -eq 1 ]; then
    
      echo "Dry-run is better than Live mode"
      if [ "$(echo "$DAYS1 < 3" | bc -l)" -eq 1 ]; then
        echo -e "\n$hr\nFREQTRADE_MODE set to $MODE\n"
        echo "FREQTRADE_MODE=$MODE" >> "$GITHUB_ENV"
        exit 0
      fi
    
      docker exec mydb mv /home/runner/data_dry /home/runner/data_dry_
      docker exec mydb mv /home/runner/data_live /home/runner/data_live_
      docker exec mydb mv /home/runner/data_dry_ /home/runner/data_live
      docker exec mydb mv /home/runner/data_live_ /home/runner/data_dry

      # Directory "models" need to remain its zip files
      if docker exec mydb test -d "/home/runner/data_dry/models"; then
        docker exec mydb mv /home/runner/data_dry/models /home/runner/data_dry_/models
        docker exec mydb mv /home/runner/data_live/models /home/runner/data_live_/models
        docker exec mydb mv /home/runner/data_dry_/models /home/runner/data_live/models
        docker exec mydb mv /home/runner/data_live_/models /home/runner/data_dry/models

        #docker exec mydb bash -c "find /home/runner/data_dry/models -type f -exec sed -i 's/data_live/data_dry/g' {} +"
        #docker exec mydb bash -c "find /home/runner/data_live/models -type f -exec sed -i 's/data_dry/data_live/g' {} +"
      fi

      docker exec mydb bash -c 'for folder in /home/runner/tradesv3_dry.*; do mv "$folder" "${folder/tradesv3_dry/tradesv3_dry_}"; done'
      docker exec mydb bash -c 'for folder in /home/runner/tradesv3_live.*; do mv "$folder" "${folder/tradesv3_live/tradesv3_live_}"; done'
      docker exec mydb bash -c 'for folder in /home/runner/tradesv3_dry_.*; do mv "$folder" "${folder/tradesv3_dry_/tradesv3_live}"; done'
      docker exec mydb bash -c 'for folder in /home/runner/tradesv3_live_.*; do mv "$folder" "${folder/tradesv3_live_/tradesv3_dry}"; done'
    else
      echo "Dry-run is not better than Live mode"
      docker exec mydb bash -c 'rm -rf /home/runner/data_dry /home/runner/tradesv3_dry.*'
      docker exec mydb bash -c 'freqtrade create-userdir --userdir /home/runner/data_dry 2>/dev/null'
      docker exec mydb bash -c 'rm -rf /home/runner/data_dry/freqaimodels /home/runner/data_dry/ft_client'
      docker exec mydb bash -c 'cp -a /home/runner/user_data/freqaimodels /home/runner/data_dry/'
      docker exec mydb bash -c 'cp -a /home/runner/user_data/ft_client /home/runner/data_dry/'
    fi   
  fi

  FILES=(
    "strategies/fibbo.py"
    "strategies/__init__.py"
    "strategies/utils/__init__.py"
    "strategies/utils/ccxt_patch.py"
    "strategies/utils/indodax_patch.py"
    "strategies/utils/dataprovider_patch.py"
    "freqaimodels/custom_models.py"
    "freqaimodels/traditional_models.py"
    "ft_client/test_client/app.py"
    "ft_client/test_client/maps.sh"
    "ft_client/test_client/supervisor.sh"
    "ft_client/test_client/results/results.txt"
    "config_examples/config_freqai.example.json"
    "config_examples/config_pairlist.example.json"
    "config_examples/config_hyperopt.example.json"
  )

  MAX_RETRIES=3
  METHOD="getInfo"
  NONCE=$(date +%s)
  METHODS="method=${METHOD}&nonce=${NONCE}"
  STATUS=$(docker exec mydb supervisorctl status freqtrade_live)
  BASE_URL="https://raw.githubusercontent.com/eq19/maps/$MAP_BRANCH/user_data"
  PARAMS_URL="https://raw.githubusercontent.com/eq19/maps/$MAP_BRANCH/pythonCode/params.py"

  # Get the config value
  curl -s -H "Authorization: token $GH_TOKEN" -H "Accept: application/vnd.github.v3+json" \
    "https://api.github.com/repos/${GITHUB_REPOSITORY}/actions/variables/JEKYLL_CONFIG" \
    | jq -r '.value' > $RUNNER_TEMP/_config.yml

  echo -e "\n$hr\nCONFIG\n$hr" && cat $RUNNER_TEMP/_config.yml
  echo -e "\n$hr\nENVIRONTMENT\n$hr" && printenv | sort

  # Configuration
  ID=$(yq '.id' $RUNNER_TEMP/_config.yml)
  CONF="/etc/supervisor/supervisord.conf"
  CONFIG="/home/runner/user_data/config.json"
  CONFIG_DRY="/home/runner/data_dry/config.json"
  CONFIG_LIVE="/home/runner/data_live/config.json"
  DRY_LOG="/home/runner/data_dry/logs/freqtrade.log"
  LIVE_LOG="/home/runner/data_live/logs/freqtrade.log"
  SUPERVISORD_CONF="$BASE_URL/ft_client/supervisord.conf"
  CONFIG_BASIC="$BASE_URL/config_examples/config_basic.example.json"
  CONFIG_PAIRLIST="$BASE_URL/config_examples/config_pairlist.example.json"
  CONFIG_EXCHANGE="$BASE_URL/config_examples/config_exchange.example.json"
  BASE_PARAMS="/home/runner/user_data/ft_client/test_client/pythonCode/params.py"
  EXCHANGE_DRY="/home/runner/data_dry/config_examples/config_exchange.example.json"
  EXCHANGE_LIVE="/home/runner/data_live/config_examples/config_exchange.example.json"
  SIGNATURE=$(echo -n "$METHODS" | openssl sha512 -hmac "$ACCESS_KEY" | cut -d' ' -f2)
  BEARER=$(gcloud auth print-identity-token --audiences=https://us-central1-marketleader.cloudfunctions.net/function)
  BALANCE=$(curl -s -X POST -H "Key: $ACCESS_API" -H "Sign: $SIGNATURE" -d "method=$METHOD" -d "nonce=$NONCE" "https://indodax.com/tapi/")
  ASSET_COUNT=$(echo "$BALANCE" | jq -r '.return.balance | to_entries | map(select(.value != 0 and .value != "0")) | length')
  PAIRS=$(curl -s -H "Authorization: token $GH_TOKEN" -H "Accept: application/vnd.github.v3+json" "https://api.github.com/repos/${GITHUB_REPOSITORY}/actions/variables/PAIRS" | jq -r '.value')

  # Strict handling
  set -euo pipefail
  docker exec mydb rm -rf "$CONFIG"
  docker exec mydb curl -sf -o "$CONFIG" "$CONFIG_BASIC"
  docker exec mydb curl -sf -o "$BASE_PARAMS" "$PARAMS_URL"  
  docker exec mydb sed -i "s|your_telegram_chat_id|$TELEGRAM_CHAT_ID|g" $CONFIG

  if ! docker exec mydb ls "$LIVE_LOG" &>/dev/null; then

    DIRS=(
      "user_data"
      "data_live"
      "data_dry"
    )
    PARAMS=(
      "PARAMS_JSON"
      "PARAMS_LIVE"
      "PARAMS_DRY"
    )

    WALLET=$(echo $BALANCE | jq '.return.balance.idr')
    if [[ "${ASSET_COUNT}" == "1" ]]; then echo $WALLET; fi

    docker exec mydb bash -c "jq '.telegram.enabled = true | .api_server.listen_port = 8081' $CONFIG > $CONFIG_DRY"
    docker exec mydb bash -c "jq '.telegram.enabled = true | .api_server.listen_port = 8082 | .dry_run = true' $CONFIG > $CONFIG_LIVE"

    docker exec mydb sed -i "s|tradesv3|tradesv3_dry|g" $CONFIG_DRY
    docker exec mydb sed -i "s|tradesv3|tradesv3_live|g" $CONFIG_LIVE
    docker exec mydb sed -i "s|your_telegram_token|$MONITOR_BOT_TOKEN|g" $CONFIG_DRY
    docker exec mydb sed -i "s|your_telegram_token|$TRADING_BOT_TOKEN|g" $CONFIG_LIVE

    docker exec mydb curl -sf -o "$CONF" "$SUPERVISORD_CONF"
    docker exec mydb sed -i "s|FREQAIMODEL_DRY|$FREQAIMODEL_DRY|g" $CONF
    docker exec mydb sed -i "s|FREQAIMODEL_LIVE|$FREQAIMODEL_LIVE|g" $CONF

    docker exec mydb mkdir -p "$(dirname "$EXCHANGE_DRY")"
    docker exec mydb curl -sf -o "$EXCHANGE_DRY" "$CONFIG_EXCHANGE"
    docker exec mydb mkdir -p "$(dirname "$EXCHANGE_LIVE")"
    docker exec mydb curl -sf -o "$EXCHANGE_LIVE" "$CONFIG_EXCHANGE"
    docker exec mydb sed -i "s|your_exchange_key|$ACCESS_API|g" $EXCHANGE_LIVE
    docker exec mydb sed -i "s|your_exchange_secret|$ACCESS_KEY|g" $EXCHANGE_LIVE

    docker exec mydb sed -i "s|TELEGRAM_CHAT_ID|$TELEGRAM_CHAT_ID|g" /freqtrade.sh
    docker exec mydb sed -i "s|WARNING_BOT_TOKEN|$WARNING_BOT_TOKEN|g" /freqtrade.sh

    docker exec mydb bash -c "jq --argjson pairs '$PAIRS' '.exchange.pair_whitelist = \$pairs' '$EXCHANGE_DRY' > config.tmp && mv config.tmp '$EXCHANGE_DRY'"
    docker exec mydb bash -c "jq --argjson pairs '$PAIRS' '.exchange.pair_whitelist = \$pairs' '$EXCHANGE_LIVE' > config.tmp && mv config.tmp '$EXCHANGE_LIVE'"

  else
  
    if docker exec mydb ls "$DRY_LOG" &>/dev/null; then

      #MODE=freqtrade_live
      echo -e "$hr\nLive mode is worse than dry-run.\nLet dry-run to take over the live mode."
            
      DIRS=(
        "user_data"
      )
      PARAMS=(
        "PARAMS_JSON"
      )

      docker exec mydb sed -i 's/_dry/_dry_/g' $CONF
      docker exec mydb sed -i 's/_live/_live_/g' $CONF
      docker exec mydb sed -i 's/_dry_/_live/g' $CONF
      docker exec mydb sed -i 's/_live_/_dry/g' $CONF

      docker exec mydb sed -i "s|8082|8081|g" $CONFIG_DRY
      docker exec mydb sed -i "s|8081|8082|g" $CONFIG_LIVE
      docker exec mydb sed -i "s|tradesv3_live|tradesv3_dry|g" $CONFIG_DRY
      docker exec mydb sed -i "s|tradesv3_dry|tradesv3_live|g" $CONFIG_LIVE

      docker exec mydb sed -i "s|your_exchange_key|$ACCESS_API|g" $EXCHANGE_LIVE
      docker exec mydb sed -i "s|your_exchange_secret|$ACCESS_KEY|g" $EXCHANGE_LIVE

      docker exec mydb sed -i 's|"dry_run": false|"dry_run": true|g' $CONFIG_DRY
      docker exec mydb sed -i 's|"dry_run": true|"dry_run": false|g' $CONFIG_LIVE
      docker exec mydb sed -i "s|$TRADING_BOT_TOKEN|$MONITOR_BOT_TOKEN|g" $CONFIG_DRY
      docker exec mydb sed -i "s|$MONITOR_BOT_TOKEN|$TRADING_BOT_TOKEN|g" $CONFIG_LIVE
      docker exec mydb bash -c "jq '.telegram.enabled = true' '$CONFIG_DRY' > /tmp/c && mv /tmp/c '$CONFIG_DRY'"
      docker exec mydb bash -c "jq '.telegram.enabled = true' '$CONFIG_LIVE' > /tmp/c && mv /tmp/c '$CONFIG_LIVE'"

      curl -L -s -X PATCH \
        -H "Accept: application/vnd.github+json" \
        -H "Authorization: Bearer $GH_TOKEN" \
        -H "X-GitHub-Api-Version: 2022-11-28" \
        -d "$(jq -n '{name:"PARAMS_DRY", value:$value}' \
        --arg value "$(docker exec mydb cat /home/runner/data_dry/strategies/fibbo.json)")" \
        https://api.github.com/repos/$GITHUB_REPOSITORY/actions/variables/PARAMS_DRY

      curl -L -s -X PATCH \
        -H "Accept: application/vnd.github+json" \
        -H "Authorization: Bearer $GH_TOKEN" \
        -H "X-GitHub-Api-Version: 2022-11-28" \
        -d "$(jq -n '{name:"PARAMS_LIVE", value:$value}' \
        --arg value "$(docker exec mydb cat /home/runner/data_live/strategies/fibbo.json)")" \
        https://api.github.com/repos/$GITHUB_REPOSITORY/actions/variables/PARAMS_LIVE

      curl -L -s -X PATCH \
        -H "Accept: application/vnd.github+json" \
        -H "Authorization: Bearer $GH_TOKEN" \
        -H "X-GitHub-Api-Version: 2022-11-28" \
        -d "$(jq -n '{name:"PARAMS_DRY", value:$value}' \
        --arg value "$(docker exec mydb cat /home/runner/data_dry/strategies/fibbo.json)")" \
        https://api.github.com/repos/$SOURCE_REPOSITORY/actions/variables/PARAMS_DRY

      curl -L -s -X PATCH \
        -H "Accept: application/vnd.github+json" \
        -H "Authorization: Bearer $GH_TOKEN" \
        -H "X-GitHub-Api-Version: 2022-11-28" \
        -d "$(jq -n '{name:"PARAMS_LIVE", value:$value}' \
        --arg value "$(docker exec mydb cat /home/runner/data_live/strategies/fibbo.json)")" \
        https://api.github.com/repos/$SOURCE_REPOSITORY/actions/variables/PARAMS_LIVE

      # Update the current file SHA of default branch
      CONTENT=$(docker exec -i mydb sh -lc 'cat /home/runner/data_live/strategies/fibbo.json' | base64 -w 0)
      FILE_PATH="user_data/strategies/tested/fibbo.json"
      SHA=$(curl -fsSLsS \
        -H "Accept: application/vnd.github+json" \
        -H "Authorization: Bearer $GH_TOKEN" \
        -H "X-GitHub-Api-Version: 2022-11-28" \
        "https://api.github.com/repos/eq19/maps/contents/$FILE_PATH?ref=$MAP_BRANCH" \
        | jq -er '.sha')

      curl -fsSLsS -X PUT \
        -H "Accept: application/vnd.github+json" \
        -H "Authorization: Bearer $GH_TOKEN" \
        -H "X-GitHub-Api-Version: 2022-11-28" \
        "https://api.github.com/repos/eq19/maps/contents/$FILE_PATH" \
        -d "{
          \"message\": \"Update fibbo.json strategy config\",
          \"branch\": \"$MAP_BRANCH\",
          \"content\": \"$CONTENT\",
          \"sha\": \"$SHA\"
        }"

    else
      echo -e "$hr\nDry-run is not better than Live mode.\nLet dry-run to challenge a new config."

      DIRS=(
        "user_data"
        "data_dry"
      )
      PARAMS=(
        "PARAMS_DRY"
        "PARAMS_JSON"
      )

      docker exec mydb bash -c "jq '.telegram.enabled = true' '$CONFIG_LIVE' > /tmp/c && mv /tmp/c '$CONFIG_LIVE'"
      docker exec mydb bash -c "jq '.telegram.enabled = true | .api_server.listen_port = 8081' $CONFIG > $CONFIG_DRY"
      docker exec mydb sed -i "s|your_telegram_token|$MONITOR_BOT_TOKEN|g" $CONFIG_DRY
      docker exec mydb sed -i "s|tradesv3|tradesv3_dry|g" $CONFIG_DRY
      docker exec mydb sed -i "s|RUN_MODE=\"dry\",FREQAI_MODEL=\"[^\"]*\"|RUN_MODE=\"dry\",FREQAI_MODEL=\"$FREQAIMODEL_DRY\"|g" $CONF
      docker exec mydb mkdir -p "$(dirname "$EXCHANGE_DRY")"
      docker exec mydb curl -sf -o "$EXCHANGE_DRY" "$CONFIG_EXCHANGE"
      docker exec mydb bash -c "jq --argjson pairs '$PAIRS' '.exchange.pair_whitelist = \$pairs' '$EXCHANGE_DRY' > config.tmp && mv config.tmp '$EXCHANGE_DRY'"
    fi 
  fi

  for idx in "${!DIRS[@]}"; do
    PARAM_NAME="${PARAMS[$idx]}"
    DIR_PATH="/home/runner/${DIRS[$idx]}"
    APP_PATH="${DIR_PATH}/ft_client/test_client/app.py"
    SCRIPT_PATH="${DIR_PATH}/ft_client/test_client/maps.sh"
    HYPEROPT_PARAM="${DIR_PATH}/strategies/hyperopt_params.json"
    ARTIFACT="${DIR_PATH}/ft_client/test_client/results/orgs.json"
    INIT_FILE="${DIR_PATH}/ft_client/test_client/pythonCode/__init__.py"
    COMPILE_FILE="${DIR_PATH}/ft_client/test_client/pythonCode/compile.py"

    docker exec mydb mkdir -p "$(dirname "$ARTIFACT")"
    docker exec mydb sed -i 's/^\(\s*\)#"compile",/\1"compile",/' $INIT_FILE
    [[ "${BYPASS_LEXERING}" == "false" ]] && docker exec mydb sed -i 's/^\(\s*\)"compile",/\1#"compile",/' $INIT_FILE

    echo -e "$hr\nFolder: ${DIR_PATH} → Params: ${PARAM_NAME}"
    for REL_PATH in "${FILES[@]}"; do
      DOWNLOAD_URL="${BASE_URL}/${REL_PATH}"
      DEST_PATH="${DIR_PATH}/${REL_PATH}"

      # Ensure parent directory exists (no file existence check)
      docker exec mydb mkdir -p "$(dirname "$DEST_PATH")"
      docker exec mydb rm -rf "$(dirname "$DEST_PATH")/strategies/__pycache__"
      docker exec mydb rm -rf "$(dirname "$DEST_PATH")/strategies/utils/__pycache__"

      # Download with retries (always overwrite
      for attempt in $(seq 1 $MAX_RETRIES); do
        echo "⌛ [Attempt $attempt/$MAX_RETRIES] Downloading: $REL_PATH"
    
        if docker exec mydb curl -sf -o "$DEST_PATH" "$DOWNLOAD_URL"; then
          if docker exec mydb test -s "$DEST_PATH"; then
            [[ "$DEST_PATH" == *.sh ]] && docker exec mydb chmod +x "$DEST_PATH"
            [[ "$DEST_PATH" == *config_pairlist* && "$BYPASS_LEXERING" != "false" ]] && "docker" exec mydb bash -c "jq '.pairlists = [{\"method\": \"StaticPairList\"}]' \"$DEST_PATH\" > tmp.json && mv tmp.json \"$DEST_PATH\""
            echo "✅ [SUCCESS] Downloaded: $DEST_PATH"
            break
          else
            echo "⚠️ [WARNING] Empty file (retrying...)"
          fi
        else
          echo "⚠️ [WARNING] Download failed (retrying...)"
        fi

        # Final attempt failure
        if [ "$attempt" -eq "$MAX_RETRIES" ]; then
          echo "❌ [ERROR] Failed to download: $REL_PATH" >&2
          exit 1
        fi
        sleep 2
      done
    done

    docker exec mydb bash -c \
      "curl -s -H 'Authorization: token $GH_TOKEN' -H 'Accept: application/vnd.github.v3+json' \
      https://api.github.com/repos/$GITHUB_REPOSITORY/actions/variables/ORGS_JSON \
      | jq -r '.value' > $ARTIFACT"
    docker exec mydb bash -c \
      "curl -s -H 'Authorization: token $GH_TOKEN' -H 'Accept: application/vnd.github.v3+json' \
      https://api.github.com/repos/$GITHUB_REPOSITORY/actions/variables/${PARAM_NAME} \
      | jq -r '.value' > ${DIR_PATH}/strategies/fibbo.json"
    docker exec -e DIR_PATH="$DIR_PATH" mydb bash -c '
      jq --slurpfile fibbo "$DIR_PATH/strategies/fibbo.json" ".stoploss = \$fibbo[0].params.stoploss.stoploss" \
      "$DIR_PATH/config.json" > /tmp/c && mv /tmp/c "$DIR_PATH/config.json"
    '
    docker exec -e BEARER="$BEARER" mydb bash -c \
      "bash ${SCRIPT_PATH} ${ID:-30} $JOBS_ID $APP_PATH $DIR_PATH $PARAM_NAME $ARTIFACT $HYPEROPT_PARAM $COMPILE_FILE $BYPASS_LEXERING"

  done

  echo -e "\n🚀 All files updated (forced overwrite)!\nFREQTRADE_MODE set to $MODE"
  echo "FREQTRADE_MODE=$MODE" >> "$GITHUB_ENV"

else

  runner_temp="${RUNNER_TEMP//\\//}"
  workspace="${GITHUB_WORKSPACE//\\//}"

  cd "$runner_temp"
  rm -rf gh-base gh-source
  git clone https://github.com/eq19/feed gh-base
  git clone --single-branch --branch gh-source $TARGET_REPO gh-source

  cd gh-source && rm -rf .git
  # merge only the portions that we need
  for d in Gemfile assets _sass _plugins _layouts _includes; do
    rm -rf "$d" && mv -f "$runner_temp/gh-base/$d" .
  done

  cd "$workspace"
  #find -not -path "./.git/*" -not -name ".git" -delete
  find . -mindepth 1 -not -path "./.git/*" -not -name ".git" -delete
  shopt -s dotglob && mv -f "$runner_temp"/gh-source/* .

  echo -e "\n$hr\nCONFIG\n$hr" && cat _config.yml
  echo -e "\n$hr\nENVIRONTMENT\n$hr" && printenv | sort
  echo -e "\n$hr\nWORKSPACE\n$hr" && ls -alR .

  message="Update main.yml file"
  if [[ "$RUN_MODE" != "MEC30" || "$BYPASS_LEXERING" == "true" ]]; then
    sed -i 's/pages-build-deployment/pages-build/g' "$1"
    message="Rename pages-build-deployment to pages-build"
  fi

  repos="repos/${TARGET_REPOSITORY}/contents/.github/workflows/main.yml"
  gh api --method PUT "$repos" -f message="$message" -f sha="$(gh api "$repos" --jq '.sha')" -f content="$(base64 -w0 "$1")" > /dev/null
fi

if [[ -z ${PASS} ]] || [[ "${PASS}" == "true" ]]; then
  echo -e "\n$hr\nGITHUB CONTEXT\n$hr"
fi
