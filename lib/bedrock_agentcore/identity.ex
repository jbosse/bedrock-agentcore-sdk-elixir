defmodule BedrockAgentcore.Identity do
  @moduledoc "Identity clients and authentication helpers."

  alias BedrockAgentcore.Identity.Client

  @spec new_client(String.t(), keyword()) :: Client.t()
  def new_client(region, opts \\ []), do: Client.new(region, opts)
end
