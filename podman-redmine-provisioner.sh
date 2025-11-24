#!/usr/bin/env bash

# =========================
# 設定（環境依存値は env で上書き可能）
# =========================

# Redmine インスタンスを配置するベースディレクトリ
BASE_DIR="${BASE_DIR:-/usr/local/it_request/podman/data2}"

# MySQL root パスワード（環境変数があればそれを優先）
MYSQL_ROOT_PASSWORD="${MYSQL_ROOT_PASSWORD:-changeme_root}"

# テンプレート系ファイル(additional_environment.rb, Gemfile, config.ru, plugins...)の置き場所
TEMPLATE_DIR="${TEMPLATE_DIR:-/usr/local/it_request/podman/shtest}"

# gem の共通配置ディレクトリ（ホスト側）
GEM_DIR="${GEM_DIR:-/home/youruser/gem_package/gems}"

# メール送信関連（必要に応じて env で上書き）
MAILFROM="${MAILFROM:-redmine_admin@example.com}"
SMTPSRV="${SMTPSRV:-smtp.example.com:25}"
MAILTO="${MAILTO:-admin@example.com}"

# 外部API（コンテナ監視・登録など）のエンドポイント（必要なら env で差し替え）
CHECK_API_BASE="${CHECK_API_BASE:-http://monitor.example.com:3199}"
CONTAINER_API_BASE="${CONTAINER_API_BASE:-http://monitor.example.com:3150}"

# 変数初期化
red_v=1
input_dir=1
user=1
port=1
mys_port=1
net=1
ipadrs=1
req_arr=()
plg_arr=()

#
# send mail用関数
#
function send_mail(){ 
  echo "コンテナ($1)が新規起動しました。" \
    | mail -s "コンテナ起動通知($1)" -S smtp="$SMTPSRV" -S from="$MAILFROM" "$MAILTO"
}

# -------------------------------------
# db_contapp(reqplugs)読み込み関数
# -------------------------------------
function db_required_plg(){
  local ver="$1"
  local result
  result=$(podman exec -it mysql_contapp mysql -u root -p"$MYSQL_ROOT_PASSWORD" db_contapp -e 'select * from reqplugs;')
  result=$(echo "$result" | grep -E -o '^\|  [0-9] \| (.*)(\n)*')
  for r in ${result[@]}
  do
    r=$(echo "$r" | grep -E -o '^[a-z]{2,}.*')
    if [ -n "$r" ]; then
      req_arr+="$r"$'\n'
    fi
  done
}

# ------------------------------------
# db_contapp(plugins)読み込み関数
# ------------------------------------
function db_redmineplgver(){
  local ver="$1"
  local result
  result=$(podman exec -it mysql_contapp mysql -u root -p"$MYSQL_ROOT_PASSWORD" db_contapp -e 'select * from plugins where version="'$ver'";')
  result=$(echo "$result" | grep -E -o '^\|  [0-9] \| (.*)(\n)*')

  for r in ${result[@]}
  do
    r=$(echo "$r" | grep -E -o '^[a-z]{2,}.*')
    if [ -n "$r" ]; then
      plg_arr+="$r"$'\n'
    fi
  done
}

# -----------------------------
# podman compose up チェック関数
# -----------------------------
function up_check() {
  ps=$(podman ps | grep "$1")
  checked=$(echo "$ps" | sed -e "s/ //g")
  checked=$(echo "$checked" | sed -e "s/.*Up[0-9]*.*/Up/g")
  echo "$checked"
}

# ---------------------------
# Redmineバージョンチェック関数
# ---------------------------
function redmine_ver() {
  local red_v_raw
  local red_vers

  red_v_raw=$(podman images)
  red_v_raw=$(echo "$red_v_raw" | grep -E -o 'red\s*([0-9]*\.[0-9]*\.[0-9]*)\s')
  red_vers=$(echo "$red_v_raw" | sed -e "s/red\s*//g")

  echo "Redmineのバージョンを選択してください"
  select v in ${red_vers[@]}
  do
    selected=$v
    break
  done

  local flg=0
  for v in ${red_vers[@]}
  do
    if [ "$selected" = "$v" ]; then
      flg=1
      break
    fi
  done
  if [ "$flg" != 1 ]; then
    echo "存在しないRedmineのバージョンです"
    input_func
  else
    eval "$1"="$selected"
  fi
}

# ---------------------------------
# 入力ディレクトリが使用可能かチェック
# ---------------------------------
function input_directory() {
  read -p "Input ディレクトリ:" input_dir
  echo "$input_dir"
  if [ -z "$input_dir" ]; then
    echo "ディレクトリを入力してください"
    input_func "$red_v"
  fi

  local dirs
  dirs=$(ls -F "$BASE_DIR")
  for d in ${dirs[@]}
  do
    d=$(echo "$d" | sed -e "s/\///g")
    if [ "$input_dir" = "$d" ]; then
      echo "そのディレクトリ名は既に使われています"
      unset input_dir
      sleep 1s
      input_func "$red_v"
    else
      eval "$1"="$input_dir"
    fi
  done
  eval "$1"="$input_dir"
}

# -------------------------------
# 入力ユーザー名が使用可能かチェック
# -------------------------------
function input_user() {
  read -p "Input ユーザー名:" user
  if [ -z "$user" ]; then
    echo "使用するユーザー名を入力してください"
    input_func "$red_v" "$input_dir"
  else
    local user_chck
    user_chck=$(cut -d: -f1 /etc/passwd | grep "$user")
    if [ -z "$user_chck" ]; then
      echo "そのユーザー名は存在しないか、使用できません"
      unset user_chck
      unset user
      sleep 1s
      input_func "$red_v" "$input_dir"
    fi
  fi
  eval "$1"="$user"
}

# ---------------------------
# Redmine用TCPポート入力用関数
# ---------------------------
function input_port() {
  read -p "Input ポート番号:" port
  if [ -z "$port" ]; then
    echo "ポート番号を入力してください"
    input_func "$red_v" "$input_dir" "$user"
  else
    port_check "$port"
    local flg=${?}
    if [ "$flg" = 1 ]; then
      input_func "$red_v" "$input_dir" "$user"
    fi
  fi
  eval "$1"="$port"
}

# ---------------------------------
# Redmine用MySQL TCPポート入力用関数
# ---------------------------------
function input_mysport() {
  read -p "Input MySQLポート番号:" mys_port
  if [ -z "$mys_port" ]; then
    echo "MySQLポート番号を入力してください"
    input_func "$red_v" "$input_dir" "$user" "$port"
  else
    port_check "$mys_port"
    local flg=${?}
    if [ "$flg" = 1 ]; then
      input_func "$red_v" "$input_dir" "$user" "$port"
      flg=0
    else
      eval "$1"="$mys_port"
    fi
  fi
}

# ----------------------
# 使用中ポートチェック関数
# ----------------------
function port_check() {
  local port=$1
  local chck
  chck=$(lsof -i:"$port")
  if [ -n "$chck" ]; then
    echo "そのポート番号は使用中です"
    return 1
  fi
}

# ----------
# 入力用関数
# ----------
function input_func(){
  if [ -n "$1" ]; then
    red_v=$1
  else
    redmine_ver red_v
  fi

  if [ -n "$2" ]; then
    input_dir=$2
  else
    input_directory input_dir
  fi

  if [ -n "$3" ]; then
    user=$3
  else
    input_user user
  fi

  if [ -n "$4" ]; then
    port=$4
  else
    input_port port
  fi

  if [ -n "$5" ]; then
    mys_port=$5
  else
    input_mysport mys_port
    return 1
  fi
}

# ---------------------------
# podman network create用関数
# ---------------------------
function podman_network(){
  echo y | podman network prune
  read -p "Input NetWork名:" net
  read -p "Input IPアドレス:" ipadrs
  ARR=(${ipadrs//./ })
  subnet=${ARR[0]}.${ARR[1]}.${ARR[2]}.0
  if [ "${ARR[3]}" != 255 ]; then
    add=${ARR[3]}
    add=$(expr "$add" + 1)
    ipadrs2=${ARR[0]}.${ARR[1]}.${ARR[2]}."$add"
  else
    ipadrs2=${ARR[0]}.${ARR[1]}.${ARR[2]}.0
  fi

  local errfile="$TEMPLATE_DIR/pod_neterr.txt"
  podman network create --subnet "$subnet"/24 --gateway "$ipadrs" "$net" 2> "$errfile"
  ipchck=$(cat "$errfile")
  if [ -n "$ipchck" ]; then
    err=$(echo "$ipchck" | grep -E -o 'Error:(.*)')
    ARR=(${err// / })
    if [ "${ARR[1]}" = "network" ]; then
      echo "そのネットワーク名は既に使われています"
      sleep 1s
      podman_network
    elif [ "${ARR[1]}" = "subnet" ]; then
      echo "そのサブネットは既に使われています"
      sleep 1s
      podman_network
    fi
  fi
  podman network rm "$net"
}

# ===== メイン処理 =====

input_func
flg=${?}
if [ "$flg" = 1 ]; then
  podman_network
fi

sleep 10s

uid=$(id "$user" | awk -F'[=()]' '{print $2}')
echo "$uid"

# ディレクトリ作り直し
if [ -d "$BASE_DIR/$input_dir" ]; then
  echo "rm"
  rm -rf "$BASE_DIR/$input_dir"
fi

mkdir -p "$BASE_DIR/$input_dir"
sleep 2s
cd "$BASE_DIR/$input_dir" || exit 1
sleep 2s
echo "$(pwd)"
dir=$(pwd)

find "$dir" -exec chown "$user" {} +

# Redmine イメージからタグ取得
pod_images=$(podman images | grep redmine)
id=$(echo "$pod_images" | grep -E -o '(([0-9]|[a-z]){12})')
ids=$(podman images | grep "$id")

str="localhost(.*)$id"
tag=$(echo "$ids" | grep -P -o "$str")

tag=${tag/"$id"}
tag=${tag//"$id"/""}
tag=${tag/ /:}
tag=${tag//" "/""}
tag=$(echo "$tag" | grep -P -o '\/(.*)')
tag=${tag//"/"/""}

# --- ここから下は基本ロジックそのまま、パスだけ TEMPLATE_DIR / GEM_DIR で差し替え ---

cat << EOF > docker-compose.yml
version: '3.1'

networks:
  $net:
    name: $net
    ipam:
      driver: default
      config:
        - subnet: $subnet/24

services:

  db_mysql:
    image: mysql:latest
    user: "$uid:30003"
    container_name: "db_$input_dir"
    restart: always
    networks:
      $net:
        ipv4_address: $ipadrs2
    environment:
      MYSQL_DATABASE: "db_$input_dir"
      MYSQL_USER: "$input_dir"
      MYSQL_PASSWORD: "$input_dir"
      MYSQL_ALLOW_EMPTY_PASSWORD: "yes"
      MYSQL_ROOT_PASSWORD: "$MYSQL_ROOT_PASSWORD"
      TZ: "Asia/Tokyo"
    volumes:
      - "./mysql:/var/lib/mysql"
    ports:
      - $mys_port:3306
EOF

mkdir "$dir/mysql"
chown -R "$user":others "$dir/mysql" | chmod 755 "$dir/mysql"

sleep 5s; podman-compose up -d

sleep 15s
check=$(up_check "db_$input_dir")
if [ "Up" != "$check" ]; then
  echo "起動エラー、再起動します"
  sleep 10s
  podman-compose up -d
  sleep 15s
fi

rm -rf Gemfile config.ru

mkdir "$dir/files" "$dir/config" "$dir/themes"
mkdir "$dir/log" "$dir/public" "$dir/plugins"
mkdir ./public/plugin_assets
find "$dir/public" -type d -exec chmod 777 {} +
cd "$dir" || exit 1

# テンプレートファイルコピー
cp "$TEMPLATE_DIR/files/additional_environment.rb" "$dir/config/additional_environment.rb"
cp "$TEMPLATE_DIR/files/Gemfile" "$dir/Gemfile"
cp "$TEMPLATE_DIR/files/config.ru" "$dir/config.ru"

cd "$TEMPLATE_DIR/plugins" || exit 1

plg_all=($(ls -l "$TEMPLATE_DIR/plugins" | awk '{print $9}'))
list_arr=()

db_required_plg

for plg in ${plg_all[@]}
do
  [ "$ZSH_VERSION" ] && setopt shwordsplit
  for req in ${req_arr[@]}
  do
    plg=$(echo "${plg}" | sed -e "s/[\r\n]\+//g")
    if [ "$plg" = "$req" ]; then
      list_arr+=("$req")
      continue 2
    fi
  done
done

db_redmineplgver "$red_v"

for list in ${list_arr[@]}
do
  for plg in ${plg_arr[@]}
  do
    echo "$plg"
    if [ "$plg" = "$list" ]; then
      echo "$list"
      cp -r "$TEMPLATE_DIR/plugins/$list" "$dir/plugins/$list"
      continue 2
    fi
  done
done

# gem ディレクトリ（環境変数 GEM_DIR を使用）
ln -s "$GEM_DIR" "$dir/gems"
find "$dir" -exec chown -R "$user":others {} +

cd "$dir" || exit 1
chown -R "$user":others "$dir"
find "$dir" -type f -exec chmod 644 {} +
find "$dir" -type d -exec chmod 755 {} +
find "$dir/public" -type d -exec chmod 777 {} +
find "$dir" -exec chown "$user":others {} +

sleep 5s
podman-compose down -v

rmdb=$(echo "$input_dir" | sed -E "s/-/_/")
echo "$rmdb"

cat << EOF > docker-compose.yml
version: '3.1'

networks:
  $net:
    name: $net
    ipam:
      driver: default

services:

  redmine:
    image: red:$red_v
    container_name: "redmine_$input_dir"
    ports:
      - $port:3000
    user: "$uid:30003"
    networks:
      $net:
    environment:
      REDMINE_DB_MYSQL: db_mysql
      REDMINE_DB_DATABASE: "db_$rmdb"
      REDMINE_DB_USERNAME: "$rmdb"
      REDMINE_DB_PASSWORD: "$rmdb"
      REDMINE_PLUGINS_MIGRATE: "true"
    volumes:
      - ./plugins:/usr/src/redmine/plugins
      - ./files:/usr/src/redmine/files
      - ./public/plugin_assets:/usr/src/redmine/public/plugin_assets
      - ./gems:/usr/src/redmine/gems
      - ./Gemfile:/usr/src/redmine/Gemfile
      - ./config.ru:/usr/src/redmine/config.ru
      - ./config/additional_environment.rb:/usr/src/redmine/config/additional_environment.rb
      - ./log:/usr/src/redmine/log

  db_mysql:
    image: mysql:latest
    container_name: "db_$input_dir"
    ports:
      - $mys_port:3306
    user: "$uid:30003"
    networks:
      $net:
    volumes:
      - "./mysql:/var/lib/mysql"
EOF

sleep 15s

podman-compose up -d
sleep 15s

check=$(up_check "redmine_$input_dir")
if [ "Up" != "$check" ]; then
  echo "起動エラー、再起動します"
  sleep 10s
  podman-compose up -d
else
  send_mail "redmine_$input_dir"
  chmod 777 "$dir"

  curl "$CHECK_API_BASE/checkcontainer/$input_dir"
  sleep 3s
  token=$(cat "$dir/token.txt")
  echo "$token"
  chmod 755 "$dir"

  curl "$CONTAINER_API_BASE/containers/create/redmine_$input_dir/$token"
fi

check=$(up_check "redmine_$input_dir")
echo "$check"

if [ "Up" != "$check" ]; then
  echo "起動エラー、再起動します"
  sleep 10s
  podman-compose up -d
  sleep 15s
  check=$(up_check "redmine_$input_dir")
  if [ "Up" != "$check" ]; then
    echo "起動に失敗しましたシステム管理者にお問い合わせください"
  fi
fi
