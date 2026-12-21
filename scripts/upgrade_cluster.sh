#!/bin/sh

# set -x

ENV_FILE='.env'


# Get value of a variable declared in a given file from this pattern: variable="value"
# Usage: get_var_value <variable>
get_var_value() {
    local variable=$1

    cat $ENV_FILE | grep -w $variable | sed '/.*#.*/d' | sed 's|.*=.*"\(.*\)".*|\1|' | head -n 1
}


# Get semver major number
# Usage: get_version_major <x.x.x>
get_version_major() {
    local ver=$1
    echo $ver | sed 's|\..*||' | sed 's|v||'
}


# Get semver minor number
# Usage: get_version_minor <x.x.x>
get_version_minor() {
    local ver=$1
    echo $ver | sed 's|.*\.\(.*\)\..*|\1|'
}


kube_ver_cur="$(kubectl get nodes -l 'node-role.kubernetes.io/control-plane' -o jsonpath='{.items[0].status.nodeInfo.kubeletVersion}')"
kube_ver_new=$(get_var_value K3S_IMAGE | sed 's|.*:||')


echo "installed: $kube_ver_cur"
echo "targetted: $kube_ver_new (from $ENV_FILE)"
echo ''


if [ "$(echo $kube_ver_cur | grep $kube_ver_new)" ]; then
    echo "cluster is already up-to-date: $kube_ver_new"
    exit
fi


# KUBERNETES MAJOR VERSIONS
kube_ver_cur_major=$(get_version_major $kube_ver_cur)
kube_ver_new_major=$(get_version_major $kube_ver_new)

major_version_diff=$(($kube_ver_new_major-$kube_ver_cur_major))
if [ $major_version_diff -ne 0 ]; then
    echo "error: this script doesn't support upgrading (nor downgrading) Kubernetes major versions ($kube_ver_cur_major -> $kube_ver_new_major)."
    echo " => follow instructions from https://docs.k3s.io/upgrades/manual"
    exit
fi


# KUBERNETES MINOR VERSIONS
kube_ver_cur_minor=$(get_version_minor $kube_ver_cur)
kube_ver_new_minor=$(get_version_minor $kube_ver_new)

minor_version_diff=$(($kube_ver_new_minor-$kube_ver_cur_minor))
if [ $minor_version_diff -ne 1 ]; then
    echo "error: Kubernetes range upgrade not supported ($kube_ver_cur_minor -> $kube_ver_new_minor is $minor_version_diff different)."
    echo ' => upgrade to each major version one by one until you reached the targetted version.'
    echo ' => do not downgrade.'
    exit
fi


read -p "proceed to cluster upgrade ($kube_ver_cur -> $kube_ver_new) ? ('yes' to accept) " user_confirmation
if [ $user_confirmation != 'yes' ]; then
    echo 'abort'
    exit
fi

echo 'upgrading...'
sleep 1

docker compose up -d --force-recreate
docker compose logs -f


exit
