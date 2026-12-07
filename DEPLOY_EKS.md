# Despliegue en AWS con Terraform y Kubernetes (Amazon EKS)

Esta guía describe cómo levantar la arquitectura Multi-AZ de AWS para **SGI-FIIS** usando **Terraform** (infraestructura) y **Kubernetes / Kustomize** (aplicaciones).

## Requisitos previos

- [AWS CLI v2](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) autenticado (`aws sts get-caller-identity`)
- [Terraform >= 1.10](https://developer.hashicorp.com/terraform/install)
- [kubectl](https://kubernetes.io/docs/tasks/tools/)
- Docker (para construir y subir imágenes a ECR)

---

## Paso 1: Levantar la infraestructura con Terraform

1. *(Recomendado)* Crea un bucket S3 con versionado para el estado remoto y descomenta el bloque `backend "s3"` en `terraform/versions.tf`.
2. Inicializa y aplica usando el perfil **económico (`dev`)** o **Multi-AZ completo (`prod`)**:

```powershell
cd terraform
terraform init
terraform plan -var-file="environments/dev.tfvars"
terraform apply -var-file="environments/dev.tfvars"
```

> Para replicar el diagrama completo en Alta Disponibilidad (2 NAT Gateways + RDS Multi-AZ + réplica de lectura + DynamoDB), usa `-var-file="environments/prod.tfvars"`.

3. Guarda los outputs al finalizar:

```powershell
terraform output
```

4. *(Opcional)* Actualiza en **AWS Secrets Manager** el secreto `sgi-fiis-<env>/backend/app-secrets` con tus valores reales de correo SMTP (`SPRING_MAIL_*`) y Microsoft Entra ID (`AZURE_*`). Los valores de PostgreSQL (`SPRING_DATASOURCE_*`) y `JWT_SECRET` ya se generan automáticamente.

---

## Paso 2: Subir las imágenes Docker a Amazon ECR

```powershell
$REGION = "us-east-1"
$ACCOUNT_ID = (aws sts get-caller-identity --query Account --output text)
$ECR = "$ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com"
$ENV = "dev"
$TAG = "v1.0.0"

aws ecr get-login-password --region $REGION | docker login --username AWS --password-stdin $ECR

docker build -t "$ECR/sgi-fiis-$ENV-backend:$TAG" ./backend
docker push "$ECR/sgi-fiis-$ENV-backend:$TAG"

docker build -t "$ECR/sgi-fiis-$ENV-frontend:$TAG" ./frontend
docker push "$ECR/sgi-fiis-$ENV-frontend:$TAG"
```

---

## Paso 3: Desplegar en Amazon EKS con Kubernetes

1. Configura `kubectl` contra el clúster creado:

```powershell
aws eks update-kubeconfig --region us-east-1 --name sgi-fiis-dev-eks
```

2. Edita `k8s/overlays/dev/kustomization.yaml` (reemplaza `<ACCOUNT_ID>` y `newTag: v1.0.0`) y `k8s/base/configmap.yaml` (si deseas configurar `AWS_S3_BUCKET_UPLOADS` o `APP_FRONTEND_URL`).
3. Aplica los manifiestos:

```powershell
kubectl apply -k k8s/overlays/dev
kubectl -n sgi-fiis get pods,svc,ingress,externalsecret
```

4. Obtén la URL pública del **Application Load Balancer (ALB)** creado automáticamente por EKS:

```powershell
kubectl -n sgi-fiis get ingress sgi-fiis-ingress -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
```

---

## Paso 4 (Opcional): Activar Route 53 + CloudFront (HTTPS)

Si tienes un dominio en Route 53:
1. Completa `domain_name`, `route53_zone_id` y `alb_dns_name` (obtenido en el paso anterior) en tu archivo `.tfvars`.
2. Ejecuta de nuevo `terraform apply -var-file="environments/prod.tfvars"`.
3. Terraform creará y validará el certificado **ACM**, la distribución **CloudFront** (cacheando el frontend y sin cachear `/api/*`) y el registro **Alias A en Route 53**.

---

## Paso 5: Activar CI/CD automático en GitHub Actions

El workflow `.github/workflows/ci-cd-eks.yml` despliega automáticamente sin Access Keys estáticas (vía OIDC):
1. Ve a **GitHub -> Settings -> Secrets and variables -> Actions**.
2. Crea el secreto `AWS_ROLE_TO_ASSUME` con el valor de `terraform output -raw github_actions_role_arn`.
3. Cada `push` a `main` (o ejecución manual desde la pestaña *Actions*) construirá las imágenes, las subirá a ECR y hará rolling update en EKS.

---

## Limpieza para evitar costos innecesarios

> **Importante:** Elimina primero el `Ingress` en Kubernetes para que AWS Load Balancer Controller borre el ALB antes de destruir la VPC con Terraform.

```powershell
kubectl delete -k k8s/overlays/dev
cd terraform
terraform destroy -var-file="environments/dev.tfvars"
```
