defmodule BedrockAgentcore.Tools.BrowserClient do
  @moduledoc "High-level client for AgentCore Browser operations."

  alias BedrockAgentcore.Aws.Client, as: AwsClient
  alias BedrockAgentcore.Aws.SigV4
  alias BedrockAgentcore.Endpoints

  @default_identifier "aws.browser.v1"
  @default_session_timeout 3600
  @default_live_view_timeout 300
  @max_live_view_timeout 300

  @type t :: %__MODULE__{
          region: String.t(),
          integration_source: String.t() | nil,
          aws_opts: keyword(),
          identifier: String.t() | nil,
          session_id: String.t() | nil
        }

  defstruct [:region, :integration_source, aws_opts: [], identifier: nil, session_id: nil]

  @spec new(String.t(), keyword()) :: t()
  def new(region, opts \\ []) do
    %__MODULE__{
      region: region,
      integration_source: Keyword.get(opts, :integration_source),
      aws_opts: Keyword.drop(opts, [:integration_source])
    }
  end

  @spec create_browser(t(), map()) :: {:ok, map()} | {:error, term()}
  def create_browser(%__MODULE__{} = client, params) when is_map(params) do
    AwsClient.invoke(:create_browser, params, request_opts(client))
  end

  @spec create_browser(t(), String.t(), String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def create_browser(%__MODULE__{} = client, name, execution_role_arn, opts) do
    params =
      %{
        "name" => name,
        "executionRoleArn" => execution_role_arn,
        "networkConfiguration" =>
          Keyword.get(opts, :network_configuration, %{"networkMode" => "PUBLIC"})
      }
      |> maybe_put("description", Keyword.get(opts, :description))
      |> maybe_put("recording", Keyword.get(opts, :recording))
      |> maybe_put("browserSigning", Keyword.get(opts, :browser_signing))
      |> maybe_put("tags", Keyword.get(opts, :tags))
      |> maybe_put("clientToken", Keyword.get(opts, :client_token))

    create_browser(client, params)
  end

  @spec delete_browser(t(), String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def delete_browser(%__MODULE__{} = client, browser_id, opts \\ []) do
    AwsClient.invoke(
      :delete_browser,
      %{"browserId" => browser_id, "clientToken" => Keyword.get(opts, :client_token)},
      request_opts(client)
    )
  end

  @spec get_browser(t(), String.t()) :: {:ok, map()} | {:error, term()}
  def get_browser(%__MODULE__{} = client, browser_id) do
    AwsClient.invoke(:get_browser, %{"browserId" => browser_id}, request_opts(client))
  end

  @spec list_browsers(t(), keyword()) :: {:ok, map()} | {:error, term()}
  def list_browsers(%__MODULE__{} = client, opts \\ []) do
    params =
      %{}
      |> maybe_put("type", Keyword.get(opts, :browser_type))
      |> maybe_put("maxResults", Keyword.get(opts, :max_results, 10))
      |> maybe_put("nextToken", Keyword.get(opts, :next_token))

    AwsClient.invoke(:list_browsers, params, request_opts(client))
  end

  @spec start(t(), keyword()) :: {:ok, t()} | {:error, term()}
  def start(%__MODULE__{} = client, opts \\ []) do
    params =
      %{
        "browserIdentifier" => Keyword.get(opts, :identifier, @default_identifier),
        "name" => Keyword.get(opts, :name, "browser-session-#{short_id()}"),
        "sessionTimeoutSeconds" =>
          Keyword.get(opts, :session_timeout_seconds, @default_session_timeout)
      }
      |> maybe_put("viewPort", normalize_viewport(Keyword.get(opts, :viewport)))

    with {:ok, response} <- AwsClient.invoke(:start_browser_session, params, request_opts(client)) do
      {:ok,
       %{
         client
         | identifier: response["browserIdentifier"] || params["browserIdentifier"],
           session_id: response["sessionId"]
       }}
    end
  end

  @spec stop(t()) :: {:ok, t()} | {:error, term()}
  def stop(%__MODULE__{identifier: nil, session_id: nil} = client), do: {:ok, client}

  def stop(%__MODULE__{} = client) do
    params = %{"browserIdentifier" => client.identifier, "sessionId" => client.session_id}

    with {:ok, _response} <- AwsClient.invoke(:stop_browser_session, params, request_opts(client)) do
      {:ok, %{client | identifier: nil, session_id: nil}}
    end
  end

  @spec get_session(t(), keyword()) :: {:ok, map()} | {:error, term()}
  def get_session(%__MODULE__{} = client, opts \\ []) do
    with {:ok, {browser_id, session_id}} <- resolve_browser_session_ids(client, opts) do
      AwsClient.invoke(
        :get_browser_session,
        %{"browserIdentifier" => browser_id, "sessionId" => session_id},
        request_opts(client)
      )
    end
  end

  @spec list_sessions(t(), keyword()) :: {:ok, map()} | {:error, term()}
  def list_sessions(%__MODULE__{} = client, opts \\ []) do
    browser_id = Keyword.get(opts, :browser_id, client.identifier)

    if is_nil(browser_id) do
      {:error, :missing_browser_id}
    else
      params =
        %{"browserIdentifier" => browser_id, "maxResults" => Keyword.get(opts, :max_results, 10)}
        |> maybe_put("status", Keyword.get(opts, :status))
        |> maybe_put("nextToken", Keyword.get(opts, :next_token))

      AwsClient.invoke(:list_browser_sessions, params, request_opts(client))
    end
  end

  @spec update_stream(t(), String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def update_stream(%__MODULE__{} = client, stream_status, opts \\ []) do
    with {:ok, {browser_id, session_id}} <- resolve_browser_session_ids(client, opts) do
      AwsClient.invoke(
        :update_browser_stream,
        %{
          "browserIdentifier" => browser_id,
          "sessionId" => session_id,
          "streamUpdate" => %{"automationStreamUpdate" => %{"streamStatus" => stream_status}}
        },
        request_opts(client)
      )
    end
  end

  @spec generate_ws_headers(t()) :: {:ok, {String.t(), map(), t()}} | {:error, term()}
  def generate_ws_headers(%__MODULE__{} = client) do
    with {:ok, client} <- ensure_started(client) do
      host =
        client.region |> Endpoints.data_plane_endpoint() |> String.replace_prefix("https://", "")

      path = "/browser-streams/#{client.identifier}/sessions/#{client.session_id}/automation"
      ws_url = "wss://#{host}#{path}"
      sign_url = "https://#{host}#{path}"

      with {:ok, headers} <-
             SigV4.sign_headers(
               :get,
               sign_url,
               %{
                 "host" => host,
                 "upgrade" => "websocket",
                 "connection" => "Upgrade",
                 "sec-websocket-version" => "13",
                 "sec-websocket-key" => websocket_key(),
                 "user-agent" => "BrowserSandbox-Client/1.0 (Session: #{client.session_id})"
               },
               "",
               request_opts(client) |> Keyword.merge(service: "bedrock-agentcore")
             ) do
        {:ok, {ws_url, canonicalize_header_names(headers), client}}
      end
    end
  end

  @spec generate_live_view_url(t(), keyword()) :: {:ok, {String.t(), t()}} | {:error, term()}
  def generate_live_view_url(%__MODULE__{} = client, opts \\ []) do
    expires = Keyword.get(opts, :expires, @default_live_view_timeout)

    cond do
      expires > @max_live_view_timeout ->
        {:error, :expires_too_large}

      true ->
        with {:ok, client} <- ensure_started(client) do
          url =
            Endpoints.data_plane_endpoint(client.region) <>
              "/browser-streams/#{client.identifier}/sessions/#{client.session_id}/live-view"

          with {:ok, signed_url} <-
                 SigV4.presign_url(
                   :get,
                   url,
                   %{},
                   request_opts(client)
                   |> Keyword.merge(service: "bedrock-agentcore", expires: expires)
                 ) do
            {:ok, {signed_url, client}}
          end
        end
    end
  end

  @spec take_control(t()) :: {:ok, map()} | {:error, term()}
  def take_control(%__MODULE__{} = client), do: update_stream(client, "DISABLED")

  @spec release_control(t()) :: {:ok, map()} | {:error, term()}
  def release_control(%__MODULE__{} = client), do: update_stream(client, "ENABLED")

  @spec with_browser_session(t(), keyword(), (t() -> term())) :: {:ok, term()} | {:error, term()}
  def with_browser_session(%__MODULE__{} = client, opts \\ [], fun) when is_function(fun, 1) do
    with {:ok, started_client} <- start(client, opts) do
      result = fun.(started_client)
      _ = stop(started_client)
      {:ok, result}
    end
  end

  defp ensure_started(%__MODULE__{identifier: nil} = client), do: start(client)
  defp ensure_started(%__MODULE__{session_id: nil} = client), do: start(client)
  defp ensure_started(client), do: {:ok, client}

  defp resolve_browser_session_ids(client, opts) do
    browser_id = Keyword.get(opts, :browser_id, client.identifier)
    session_id = Keyword.get(opts, :session_id, client.session_id)

    if is_nil(browser_id) or is_nil(session_id) do
      {:error, :missing_browser_or_session_id}
    else
      {:ok, {browser_id, session_id}}
    end
  end

  defp normalize_viewport(nil), do: nil

  defp normalize_viewport(%{width: width, height: height}),
    do: %{"width" => width, "height" => height}

  defp normalize_viewport(%{"width" => _width, "height" => _height} = viewport), do: viewport

  defp normalize_viewport(_), do: nil

  defp request_opts(%__MODULE__{} = client) do
    client.aws_opts
    |> Keyword.put_new(:region, client.region)
    |> Keyword.put_new(:integration_source, client.integration_source)
  end

  defp short_id do
    :crypto.strong_rand_bytes(4)
    |> Base.encode16(case: :lower)
  end

  defp websocket_key do
    :crypto.strong_rand_bytes(16)
    |> Base.encode64(padding: true)
  end

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)

  defp canonicalize_header_names(headers) do
    headers
    |> Enum.map(fn {key, value} ->
      {key |> to_string() |> String.split("-") |> Enum.map_join("-", &String.capitalize/1), value}
    end)
    |> Map.new()
  end
end
