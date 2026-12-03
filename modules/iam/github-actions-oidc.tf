
# ─── GitHub Actions OIDC Federation ─────────────────────────────────────
#
# Allows GitHub Actions workflows to assume an AWS IAM role
# without storing long-lived AWS credentials in GitHub Secrets.
#
# GitHub OIDC subject format:
# repo:ORGANIZATION@ORG_ID/REPOSITORY@REPO_ID:ref:refs/heads/BRANCH

# ─── OIDC Provider ──────────────────────────────────────────────────────

resource "aws_iam_openid_connect_provider" "github_actions" {
  url = "https://token.actions.githubusercontent.com"

  client_id_list = [
    "sts.amazonaws.com"
  ]

  tags = {
    Name    = "github-actions-oidc-provider"
    Project = var.project
  }
}

# ─── IAM Trust Policy ───────────────────────────────────────────────────

data "aws_iam_policy_document" "github_actions_assume_role" {
  statement {
    effect = "Allow"

    actions = [
      "sts:AssumeRoleWithWebIdentity"
    ]

    principals {
      type = "Federated"

      identifiers = [
        aws_iam_openid_connect_provider.github_actions.arn
      ]
    }

    # Validate OIDC audience
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"

      values = [
        "sts.amazonaws.com"
      ]
    }

    # Validate GitHub repository and branch
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"

      values = [
        "repo:zenpharma3@363904508/frontend@1482387230:ref:refs/heads/main",
        "repo:zenpharma3@363904508/frontend@1482387230:ref:refs/heads/develop",
      ]
    }
  }
}

# ─── IAM Role ───────────────────────────────────────────────────────────

resource "aws_iam_role" "github_actions_ci" {
  name = "${var.project}-${var.env}-github-actions-role"

  assume_role_policy = data.aws_iam_policy_document.github_actions_assume_role.json

  max_session_duration = 3600

  tags = {
    Name    = "${var.project}-${var.env}-github-actions-role"
    Env     = var.env
    Project = var.project
  }
}

# ─── IAM Permissions Policy ─────────────────────────────────────────────

resource "aws_iam_policy" "github_actions_ci_policy" {
  name        = "${var.project}-${var.env}-github-actions-policy"
  description = "Allow GitHub Actions CI to push images to ECR and read EKS cluster info"

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [

      # ECR Authentication
      {
        Sid    = "ECRAuth"
        Effect = "Allow"

        Action = [
          "ecr:GetAuthorizationToken"
        ]

        Resource = "*"
      },

      # ECR Image Push and Repository Access
      {
        Sid    = "ECRPush"
        Effect = "Allow"

        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage",
          "ecr:PutImage",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:DescribeRepositories",
          "ecr:ListImages",
          "ecr:DescribeImages"
        ]

        Resource = "arn:aws:ecr:*:${var.aws_account_id}:repository/*"
      },

      # EKS Cluster Read Access
      {
        Sid    = "EKSRead"
        Effect = "Allow"

        Action = [
          "eks:DescribeCluster",
          "eks:ListClusters"
        ]

        Resource = "*"
      }
    ]
  })
}

# ─── Attach Policy to IAM Role ──────────────────────────────────────────

resource "aws_iam_role_policy_attachment" "github_actions_ci_policy_attachment" {
  role       = aws_iam_role.github_actions_ci.name
  policy_arn = aws_iam_policy.github_actions_ci_policy.arn
}
