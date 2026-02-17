defmodule BedrockAgentcore.ToolsConfigTest do
  use ExUnit.Case

  alias BedrockAgentcore.Tools.Config
  alias BedrockAgentcore.Tools.Config.NetworkConfiguration
  alias BedrockAgentcore.Tools.Config.ViewportConfiguration

  test "builds browser config with web bot auth" do
    config =
      Config.create_browser_config(
        name: "browser-one",
        execution_role_arn: "arn:aws:iam::123456789012:role/BrowserRole",
        enable_web_bot_auth: true,
        enable_recording: true,
        recording_bucket: "my-bucket"
      )

    map = Config.BrowserConfiguration.to_map(config)

    assert map["name"] == "browser-one"
    assert map["browserSigning"]["enabled"] == true
    assert map["recording"]["s3Location"]["bucket"] == "my-bucket"
  end

  test "network configuration helpers" do
    assert NetworkConfiguration.to_map(NetworkConfiguration.public()) == %{
             "networkMode" => "PUBLIC"
           }

    vpc = NetworkConfiguration.vpc(["sg-1"], ["subnet-1"])
    assert vpc.network_mode == "VPC"
    assert NetworkConfiguration.to_map(vpc)["vpcConfig"]["securityGroups"] == ["sg-1"]
  end

  test "viewport presets" do
    assert ViewportConfiguration.to_map(ViewportConfiguration.desktop_hd()) == %{
             "width" => 1920,
             "height" => 1080
           }

    assert ViewportConfiguration.mobile().width == 375
  end
end
