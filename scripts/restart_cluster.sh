#!/bin/sh

# set -x

ENV_FILE='.env'


# Get value of a variable declared in a given file from this pattern: variable="value"
# Usage: get_var_value <variable>
get_var_value() {
    local variable=$1

    cat $ENV_FILE | grep -w $variable | sed '/.*#.*/d' | sed 's|.*=.*"\(.*\)".*|\1|' | head -n 1
}


kube_ver_cur="$(kubectl get nodes -l 'node-role.kubernetes.io/control-plane' -o jsonpath='{.items[0].status.nodeInfo.kubeletVersion}')"
kube_ver_new=$(get_var_value K3S_IMAGE | sed 's|.*:||')


if [ ! "$(echo $kube_ver_cur | grep $kube_ver_new)" ]; then
    echo "error: can't restart cluster because $ENV_FILE/K3S_IMAGE=$kube_ver_new is a different version from the running cluster ($kube_ver_cur)"
    exit
fi


read -p "proceed to cluster restart ? ('yes' to accept) " user_confirmation
if [ $user_confirmation != 'yes' ]; then
    echo 'abort'
    exit
fi


echo 'restarting...'
sleep 1

docker compose up -d --force-recreate
docker compose logs -f


exit
