defmodule BedrockAgentcore do
  @moduledoc """
  Elixir SDK for AWS Bedrock AgentCore.

  This package mirrors the high-level surface of the Python SDK with modules for:

  - `BedrockAgentcore.Runtime` (runtime app and WebSocket auth client)
  - `BedrockAgentcore.Tools` (browser and code interpreter clients)
  - `BedrockAgentcore.Memory` (memory clients and session helpers)
  - `BedrockAgentcore.Identity` (identity APIs and auth helpers)
  """

  alias BedrockAgentcore.Runtime.App

  @doc "Create a new runtime app instance."
  @spec new_runtime_app(keyword()) :: App.t()
  def new_runtime_app(opts \\ []), do: App.new(opts)
end
