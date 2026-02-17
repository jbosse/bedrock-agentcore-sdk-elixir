defmodule BedrockAgentcore.Aws.SigV4Test do
  use ExUnit.Case

  alias BedrockAgentcore.Aws.SigV4

  @datetime ~U[2026-02-17 12:00:00Z]

  @opts [
    access_key_id: "AKIDEXAMPLE",
    secret_access_key: "wJalrXUtnFEMI/K7MDENG+bPxRfiCYEXAMPLEKEY",
    region: "us-west-2",
    service: "bedrock-agentcore",
    datetime: @datetime
  ]

  test "sign_headers adds authorization and x-amz-date" do
    {:ok, headers} =
      SigV4.sign_headers(
        :get,
        "https://bedrock-agentcore.us-west-2.amazonaws.com/ping",
        %{},
        "",
        @opts
      )

    assert is_binary(headers["authorization"])
    assert String.contains?(headers["authorization"], "Credential=AKIDEXAMPLE/")
    assert headers["x-amz-date"] == "20260217T120000Z"
  end

  test "presign_url includes SigV4 query parameters" do
    {:ok, url} =
      SigV4.presign_url(
        :get,
        "https://bedrock-agentcore.us-west-2.amazonaws.com/runtimes/test/ws",
        %{},
        Keyword.put(@opts, :expires, 300)
      )

    assert String.contains?(url, "X-Amz-Algorithm=AWS4-HMAC-SHA256")
    assert String.contains?(url, "X-Amz-Credential=AKIDEXAMPLE")
    assert String.contains?(url, "X-Amz-Signature=")
  end
end
