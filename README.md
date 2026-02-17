# bedrock-agentcore-sdk-elixir

Elixir SDK for AWS Bedrock AgentCore, modeled after the Python SDK:
[aws/bedrock-agentcore-sdk-python](https://github.com/aws/bedrock-agentcore-sdk-python).

## Features

- Runtime app server (`/invocations`, `/ping`) with task health state
- SigV4 runtime WebSocket auth + presigned URL generation
- Browser client (`create/list/start/stop/session/stream/live-view`)
- Code Interpreter client (`create/list/start/stop/invoke/upload/download`)
- Memory clients (control + data plane wrappers)
- Memory session manager helpers for conversational turns
- Identity client + auth helper utilities

## Installation

Add to your `mix.exs` dependencies:

```elixir
def deps do
  [
    {:bedrock_agentcore_sdk_elixir, "~> 0.1.0"}
  ]
end
```

## Credentials and Region

The SDK resolves credentials from:

- explicit options (`access_key_id`, `secret_access_key`, `session_token`, `region`)
- environment (`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN`, `AWS_REGION`)

Endpoints can be overridden with:

- `BEDROCK_AGENTCORE_DP_ENDPOINT`
- `BEDROCK_AGENTCORE_CP_ENDPOINT`

## Quick Start: Runtime App

```elixir
app =
  BedrockAgentcore.Runtime.new_app(debug: false)
  |> BedrockAgentcore.Runtime.App.entrypoint(fn payload ->
    %{"echo" => payload}
  end)

{:ok, _pid} = BedrockAgentcore.Runtime.App.run(app, port: 8080)
```

## Runtime WebSocket Auth

```elixir
client = BedrockAgentcore.Runtime.new_client("us-west-2", access_key_id: "...", secret_access_key: "...")

{:ok, {url, headers}} =
  BedrockAgentcore.Runtime.AgentCoreRuntimeClient.generate_ws_connection(
    client,
    "arn:aws:bedrock-agentcore:us-west-2:123456789012:runtime/my-runtime"
  )
```

## Browser Client

```elixir
browser = BedrockAgentcore.Tools.new_browser_client("us-west-2")

{:ok, browser} = BedrockAgentcore.Tools.BrowserClient.start(browser)
{:ok, session} = BedrockAgentcore.Tools.BrowserClient.get_session(browser)
{:ok, browser} = BedrockAgentcore.Tools.BrowserClient.stop(browser)
```

## Code Interpreter Client

```elixir
ci = BedrockAgentcore.Tools.new_code_interpreter("us-west-2")

{:ok, {result, ci}} = BedrockAgentcore.Tools.CodeInterpreter.execute_code(ci, "print('hello')")
{:ok, {files, _ci}} = BedrockAgentcore.Tools.CodeInterpreter.download_files(ci, ["output.txt"])
```

## Memory

```elixir
memory = BedrockAgentcore.Memory.new_client("us-west-2")

{:ok, created} =
  BedrockAgentcore.Memory.Client.create_memory(memory,
    name: "support-memory",
    strategies: []
  )
```

## Identity

```elixir
identity = BedrockAgentcore.Identity.new_client("us-west-2")

{:ok, token} =
  BedrockAgentcore.Identity.Client.get_token(identity,
    provider_name: "my-provider",
    auth_flow: "M2M",
    scopes: ["read"],
    agent_identity_token: "workload-token"
  )
```

## Development

```bash
mix deps.get
mix test
```
