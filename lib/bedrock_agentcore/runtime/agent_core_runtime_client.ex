defmodule BedrockAgentcore.Runtime.AgentCoreRuntimeClient do
  @moduledoc """
  Client for generating WebSocket authentication for AgentCore Runtime.
  """

  alias BedrockAgentcore.Aws.SigV4
  alias BedrockAgentcore.Endpoints

  @default_presigned_timeout 300
  @max_presigned_timeout 300

  @type t :: %__MODULE__{region: String.t(), aws_opts: keyword()}
  defstruct [:region, aws_opts: []]

  @spec new(String.t(), keyword()) :: t()
  def new(region, opts \\ []), do: %__MODULE__{region: region, aws_opts: opts}

  @spec parse_runtime_arn(String.t()) :: {:ok, map()} | {:error, :invalid_runtime_arn}
  def parse_runtime_arn(runtime_arn) when is_binary(runtime_arn) do
    case String.split(runtime_arn, ":") do
      ["arn", "aws", "bedrock-agentcore", region, account_id, resource] ->
        case String.split(resource, "/", parts: 2) do
          ["runtime", runtime_id] when runtime_id != "" and region != "" and account_id != "" ->
            {:ok, %{"region" => region, "account_id" => account_id, "runtime_id" => runtime_id}}

          _ ->
            {:error, :invalid_runtime_arn}
        end

      _ ->
        {:error, :invalid_runtime_arn}
    end
  end

  @spec generate_ws_connection(t(), String.t(), keyword()) ::
          {:ok, {String.t(), map()}} | {:error, term()}
  def generate_ws_connection(%__MODULE__{} = client, runtime_arn, opts \\ []) do
    with {:ok, _} <- parse_runtime_arn(runtime_arn),
         {:ok, ws_url} <- build_websocket_url(client, runtime_arn, opts),
         {:ok, headers} <- sign_websocket_headers(client, ws_url, session_id(opts)) do
      {:ok, {ws_url, headers}}
    end
  end

  @spec generate_presigned_url(t(), String.t(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def generate_presigned_url(%__MODULE__{} = client, runtime_arn, opts \\ []) do
    expires = Keyword.get(opts, :expires, @default_presigned_timeout)

    cond do
      expires > @max_presigned_timeout ->
        {:error, :expires_too_large}

      true ->
        with {:ok, _} <- parse_runtime_arn(runtime_arn),
             {:ok, ws_url} <- build_websocket_url(client, runtime_arn, opts),
             presign_url <- ws_url |> String.replace_prefix("wss://", "https://"),
             {:ok, signed_url} <-
               SigV4.presign_url(
                 :get,
                 presign_url,
                 %{},
                 client.aws_opts
                 |> Keyword.merge(
                   service: "bedrock-agentcore",
                   region: client.region,
                   expires: expires
                 )
               ) do
          {:ok, String.replace_prefix(signed_url, "https://", "wss://")}
        end
    end
  end

  @spec generate_ws_connection_oauth(t(), String.t(), String.t(), keyword()) ::
          {:ok, {String.t(), map()}} | {:error, term()}
  def generate_ws_connection_oauth(%__MODULE__{} = client, runtime_arn, bearer_token, opts \\ []) do
    with true <- is_binary(bearer_token) and bearer_token != "",
         {:ok, _} <- parse_runtime_arn(runtime_arn),
         {:ok, ws_url} <- build_websocket_url(client, runtime_arn, opts) do
      host =
        ws_url |> String.replace_prefix("wss://", "https://") |> URI.parse() |> Map.fetch!(:host)

      session_id = session_id(opts)

      headers = %{
        "Authorization" => "Bearer #{bearer_token}",
        "X-Amzn-Bedrock-AgentCore-Runtime-Session-Id" => session_id,
        "Host" => host,
        "Connection" => "Upgrade",
        "Upgrade" => "websocket",
        "Sec-WebSocket-Key" => websocket_key(),
        "Sec-WebSocket-Version" => "13",
        "User-Agent" => "OAuth-WebSocket-Client/1.0"
      }

      {:ok, {ws_url, headers}}
    else
      false -> {:error, :missing_bearer_token}
      error -> error
    end
  end

  defp build_websocket_url(%__MODULE__{} = client, runtime_arn, opts) do
    host =
      client.region
      |> Endpoints.data_plane_endpoint()
      |> String.replace_prefix("https://", "")

    encoded_arn = URI.encode_www_form(runtime_arn)
    path = "/runtimes/#{encoded_arn}/ws"

    query_pairs =
      []
      |> maybe_put_qualifier(Keyword.get(opts, :endpoint_name))
      |> append_custom_headers(Keyword.get(opts, :custom_headers, %{}))

    query =
      query_pairs
      |> Enum.reject(fn {_k, v} -> is_nil(v) end)
      |> Enum.map_join("&", fn {key, value} ->
        "#{URI.encode_www_form(to_string(key))}=#{URI.encode_www_form(to_string(value))}"
      end)

    url =
      if query == "" do
        "wss://#{host}#{path}"
      else
        "wss://#{host}#{path}?#{query}"
      end

    {:ok, url}
  end

  defp sign_websocket_headers(client, ws_url, session_id) do
    https_url = String.replace_prefix(ws_url, "wss://", "https://")
    uri = URI.parse(https_url)

    base_headers =
      %{
        "host" => uri.host,
        "upgrade" => "websocket",
        "connection" => "Upgrade",
        "sec-websocket-version" => "13",
        "sec-websocket-key" => websocket_key(),
        "user-agent" => "AgentCoreRuntimeClient/1.0"
      }

    case SigV4.sign_headers(
           :get,
           https_url,
           base_headers,
           "",
           client.aws_opts |> Keyword.merge(service: "bedrock-agentcore", region: client.region)
         ) do
      {:ok, headers} ->
        {:ok,
         headers
         |> Map.put("x-amzn-bedrock-agentcore-runtime-session-id", session_id)
         |> canonical_header_names()}

      error ->
        error
    end
  end

  defp session_id(opts) do
    Keyword.get_lazy(opts, :session_id, fn ->
      :crypto.strong_rand_bytes(16) |> Base.encode16(case: :lower)
    end)
  end

  defp websocket_key do
    :crypto.strong_rand_bytes(16)
    |> Base.encode64(padding: true)
  end

  defp maybe_put_qualifier(pairs, nil), do: pairs
  defp maybe_put_qualifier(pairs, value), do: [{"qualifier", value} | pairs]

  defp append_custom_headers(pairs, custom_headers) when is_map(custom_headers) do
    Enum.reduce(custom_headers, pairs, fn {k, v}, acc -> [{k, v} | acc] end)
  end

  defp append_custom_headers(pairs, _), do: pairs

  defp canonical_header_names(headers) do
    headers
    |> Enum.map(fn {key, value} -> {title_case_header(key), value} end)
    |> Map.new()
  end

  defp title_case_header(key) do
    key
    |> to_string()
    |> String.split("-")
    |> Enum.map_join("-", &String.capitalize/1)
  end
end
