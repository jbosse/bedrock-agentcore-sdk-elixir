defmodule BedrockAgentcoreTest do
  use ExUnit.Case

  test "creates a runtime app" do
    app = BedrockAgentcore.new_runtime_app()
    assert %BedrockAgentcore.Runtime.App{} = app
  end
end
