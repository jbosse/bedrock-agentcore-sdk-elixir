defmodule BedrockAgentcore.Memory do
  @moduledoc "Memory clients and session helpers for AgentCore Memory."

  alias BedrockAgentcore.Memory.Client
  alias BedrockAgentcore.Memory.ControlPlaneClient
  alias BedrockAgentcore.Memory.SessionManager

  @spec new_client(String.t() | nil, keyword()) :: Client.t()
  def new_client(region \\ nil, opts \\ []), do: Client.new(region, opts)

  @spec new_control_plane_client(keyword()) :: ControlPlaneClient.t()
  def new_control_plane_client(opts \\ []), do: ControlPlaneClient.new(opts)

  @spec new_session_manager(String.t(), keyword()) :: SessionManager.t()
  def new_session_manager(memory_id, opts \\ []), do: SessionManager.new(memory_id, opts)
end
