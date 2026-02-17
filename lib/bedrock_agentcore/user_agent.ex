defmodule BedrockAgentcore.UserAgent do
  @moduledoc false

  @spec build(String.t() | nil) :: String.t()
  def build(integration_source \\ nil) do
    base = "bedrock-agentcore/#{sdk_version()}"

    case sanitize(integration_source) do
      nil -> base
      sanitized -> "#{base} (integration_source=#{sanitized})"
    end
  end

  defp sdk_version do
    case Application.spec(:bedrock_agentcore_sdk_elixir, :vsn) do
      nil -> "unknown"
      vsn -> List.to_string(vsn)
    end
  rescue
    _ -> "unknown"
  end

  defp sanitize(nil), do: nil
  defp sanitize(""), do: nil

  defp sanitize(source) when is_binary(source) do
    source
    |> String.downcase()
    |> String.to_charlist()
    |> Enum.filter(&valid_source_char?/1)
    |> to_string()
    |> case do
      "" -> nil
      value -> value
    end
  end

  defp sanitize(_), do: nil

  defp valid_source_char?(char) do
    (char >= ?a and char <= ?z) or (char >= ?0 and char <= ?9) or char in ~c"-_"
  end
end
