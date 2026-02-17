defmodule BedrockAgentcore.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      BedrockAgentcore.Runtime.State
    ]

    opts = [strategy: :one_for_one, name: BedrockAgentcore.Supervisor]
    Supervisor.start_link(children, opts)
  end
end
