defmodule BedrockAgentcore.Endpoints do
  @moduledoc false

  @default_region "us-west-2"

  @spec data_plane_endpoint(String.t() | nil) :: String.t()
  def data_plane_endpoint(region \\ nil) do
    System.get_env("BEDROCK_AGENTCORE_DP_ENDPOINT") ||
      "https://bedrock-agentcore.#{resolve_region(region)}.amazonaws.com"
  end

  @spec control_plane_endpoint(String.t() | nil) :: String.t()
  def control_plane_endpoint(region \\ nil) do
    System.get_env("BEDROCK_AGENTCORE_CP_ENDPOINT") ||
      "https://bedrock-agentcore-control.#{resolve_region(region)}.amazonaws.com"
  end

  @spec resolve_region(String.t() | nil) :: String.t()
  def resolve_region(region) when is_binary(region) and byte_size(region) > 0, do: region

  def resolve_region(_region) do
    System.get_env("AWS_REGION") || System.get_env("AWS_DEFAULT_REGION") || @default_region
  end
end
