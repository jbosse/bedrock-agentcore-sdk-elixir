defmodule BedrockAgentcore.RuntimeClientTest do
  use ExUnit.Case

  alias BedrockAgentcore.Runtime.AgentCoreRuntimeClient

  test "parses runtime arn" do
    client = AgentCoreRuntimeClient.new("us-west-2")

    assert {:ok, parsed} =
             AgentCoreRuntimeClient.parse_runtime_arn(
               "arn:aws:bedrock-agentcore:us-west-2:123456789012:runtime/my-runtime"
             )

    assert parsed["runtime_id"] == "my-runtime"
    assert parsed["region"] == "us-west-2"
    assert client.region == "us-west-2"
  end

  test "rejects invalid runtime arn" do
    assert {:error, :invalid_runtime_arn} =
             AgentCoreRuntimeClient.parse_runtime_arn("arn:invalid")
  end
end
