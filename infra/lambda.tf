# The server runs as a container image on Lambda behind a function URL: HTTPS out of the box, no
# load balancer, and nothing billed while idle. A connector that is called a few times a day stays
# inside the free tier. The Lambda Web Adapter in Dockerfile.lambda turns each invocation into an
# HTTP request to the Node server on port 3000.
#
# The function URL is open (auth NONE) on purpose: the server itself demands a Spotify access token
# on every /mcp request (MCP_AUTH=spotify) and sends anyone without one to Spotify's sign-in. It
# holds no secret and no token of its own, so a caller can only ever act on their own account.

data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda" {
  name               = "${local.name}-lambda"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

# Logs only. The function calls nothing in AWS.
resource "aws_iam_role_policy_attachment" "lambda_logs" {
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${local.name}"
  retention_in_days = 30
}

resource "aws_lambda_function" "app" {
  function_name = local.name
  role          = aws_iam_role.lambda.arn
  package_type  = "Image"
  image_uri     = "${aws_ecr_repository.app.repository_url}:${var.image_tag}"
  architectures = ["arm64"]
  memory_size   = 512
  # A streamed GET /mcp stays open until the timeout; tool calls finish in a second or two.
  timeout = 60

  environment {
    variables = merge(
      {
        AWS_LWA_PORT        = "3000"
        AWS_LWA_INVOKE_MODE = "response_stream"
        MCP_TRANSPORT       = "http"
        MCP_HTTP_HOST       = "0.0.0.0"
        MCP_HTTP_PORT       = "3000"
        MCP_AUTH            = "spotify"
      },
      var.resource_url == "" ? {} : { SPOTIFY_RESOURCE_URL = var.resource_url },
    )
  }

  logging_config {
    log_format = "Text"
    log_group  = aws_cloudwatch_log_group.lambda.name
  }

  # The deploy workflow moves the image forward; apply must not roll it back to var.image_tag.
  lifecycle {
    ignore_changes = [image_uri]
  }

  depends_on = [aws_iam_role_policy_attachment.lambda_logs]
}

resource "aws_lambda_function_url" "app" {
  function_name      = aws_lambda_function.app.function_name
  authorization_type = "NONE"
  invoke_mode        = "RESPONSE_STREAM"
}

# A function URL with auth NONE needs both statements (AWS's model since late 2025): one for the
# URL, and one for the invoke itself, limited to invokes that come through the URL.
resource "aws_lambda_permission" "url" {
  statement_id           = "FunctionUrlPublic"
  action                 = "lambda:InvokeFunctionUrl"
  function_name          = aws_lambda_function.app.function_name
  principal              = "*"
  function_url_auth_type = "NONE"
}

resource "aws_lambda_permission" "url_invoke" {
  statement_id             = "FunctionUrlInvoke"
  action                   = "lambda:InvokeFunction"
  function_name            = aws_lambda_function.app.function_name
  principal                = "*"
  invoked_via_function_url = true
}
