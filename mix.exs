defmodule BedrockAgentcore.MixProject do
  use Mix.Project

  def project do
    [
      app: :bedrock_agentcore_sdk_elixir,
      version: "0.1.0",
      elixir: "~> 1.19",
      name: "bedrock-agentcore-sdk-elixir",
      description:
        "Elixir SDK for AWS Bedrock AgentCore runtime, memory, tools, and identity APIs",
      source_url: "https://github.com/jbosse/bedrock-agentcore-sdk-elixir",
      package: package(),
      start_permanent: Mix.env() == :prod,
      deps: deps()
    ]
  end

  def application do
    [
      extra_applications: [:logger, :crypto],
      mod: {BedrockAgentcore.Application, []}
    ]
  end

  defp deps do
    [
      {:jason, "~> 1.4"},
      {:plug, "~> 1.15"},
      {:bandit, "~> 1.5"},
      {:req, "~> 0.5"},
      {:ex_aws, "~> 2.5"},
      {:hackney, "~> 1.20"},
      {:ex_doc, ">= 0.0.0", only: :dev, runtime: false},
      {:stream_data, "~> 1.1", only: :test}
    ]
  end

  defp package do
    [
      licenses: ["Apache-2.0"],
      links: %{
        "GitHub" => "https://github.com/jbosse/bedrock-agentcore-sdk-elixir",
        "AgentCore Docs" =>
          "https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/what-is-bedrock-agentcore.html"
      }
    ]
  end
end
