defmodule BedrockAgentcore.Tools do
  @moduledoc "Bedrock AgentCore tools clients."

  alias BedrockAgentcore.Tools.BrowserClient
  alias BedrockAgentcore.Tools.CodeInterpreter

  @spec new_browser_client(String.t(), keyword()) :: BrowserClient.t()
  def new_browser_client(region, opts \\ []), do: BrowserClient.new(region, opts)

  @spec new_code_interpreter(String.t(), keyword()) :: CodeInterpreter.t()
  def new_code_interpreter(region, opts \\ []), do: CodeInterpreter.new(region, opts)
end
