defmodule BedrockAgentcore.Runtime do
  @moduledoc "Runtime modules for Bedrock AgentCore applications."

  alias BedrockAgentcore.Runtime.AgentCoreRuntimeClient
  alias BedrockAgentcore.Runtime.App
  alias BedrockAgentcore.Runtime.BedrockAgentCoreContext
  alias BedrockAgentcore.Runtime.RequestContext

  @doc "Create a runtime app instance."
  @spec new_app(keyword()) :: App.t()
  def new_app(opts \\ []), do: App.new(opts)

  @doc "Create a runtime WebSocket client."
  @spec new_client(String.t(), keyword()) :: AgentCoreRuntimeClient.t()
  def new_client(region, opts \\ []), do: AgentCoreRuntimeClient.new(region, opts)

  @doc false
  defdelegate set_workload_access_token(token), to: BedrockAgentCoreContext
  defdelegate get_workload_access_token(), to: BedrockAgentCoreContext
  defdelegate get_request_id(), to: BedrockAgentCoreContext
  defdelegate get_session_id(), to: BedrockAgentCoreContext

  @type request_context :: RequestContext.t()
end
