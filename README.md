![Static Badge](https://img.shields.io/badge/Cosmo%20Tech-%23FFB039?style=for-the-badge)
![Static Badge](https://img.shields.io/badge/On_premise-%23BBE3F8?style=for-the-badge)

#  Kubernetes cluster

## Requirements
* 1 host with
    * [resources requirements](https://github.com/Cosmo-Tech/platform-onpremise#minimal-resources-requirements)
    * [docker & docker-compose](https://docs.docker.com/engine/install/)
    * [kubectl](https://kubernetes.io/docs/tasks/tools/)
* [Network](https://github.com/Cosmo-Tech/platform-onpremise#network-requirements)

## How to
> [!NOTE]
> Default `.env` parameters are using `hardened k3s images` provided from the Cosmo Tech registry (an administrator must give you an access). \
> Or you can overwrite default images from `.env` to use the `official k3s images`

* Get `docker-compose.yaml`
    * Cosmo Tech registry authentication
        ```
        echo 'YOUR_TOKEN' | docker login registry.cosmotech.com -u 'YOUR_USERNAME' --password-stdin
        ```
* Copy `.env.example` to your private `.env`, and replace the `changeme` default values
* Run the cluster
    ```
    docker compose up -d --force-recreate && docker-compose logs -f
    ```
* Get the `kubeconfig` file
    ```
    cat kubeconfig/kubeconfig.yaml
    ```

## Known errors
* None for now

## Minimal resources requirements
> Note: these requirements are minimals, and can be differents depending on your situation.

| Host                              | CPU | Memory | Storage | Usage
|-----------------------------------|-----|--------|---------|----------------------------------------
| k3s control-plane                 | [requirements](https://docs.k3s.io/installation/requirements?os=debian#hardware) | [requirements](https://docs.k3s.io/installation/requirements?os=debian#hardware) | N/A     | Kubernetes control-plane
| k3s node cosmotech.com/services   | TO FILL  | TO FILL  | TO FILL  | Cosmo Tech platform services
| k3s node cosmotech.com/basic      | TO FILL  | TO FILL  | TO FILL   | Cosmo Tech platform simulations

## Network requirements
* to fill


<br>

## License
This project is licensed under the MIT License. See the [LICENSE file](https://raw.githubusercontent.com/Cosmo-Tech/platform-onpremise/main/LICENSE.md) for details.

<br>
<br>

Made with :heart: by Cosmo Tech DevOps team
