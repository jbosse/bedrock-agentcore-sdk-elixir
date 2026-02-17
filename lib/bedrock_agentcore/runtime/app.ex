defmodule BedrockAgentcore.Runtime.App do
  @moduledoc """
  Bedrock AgentCore runtime app.

  This module provides an API similar to the Python `BedrockAgentCoreApp` with
  a local `/invocations` and `/ping` server for running agent handlers.
  """

  alias BedrockAgentcore.Runtime.BedrockAgentCoreContext
  alias BedrockAgentcore.Runtime.Models
  alias BedrockAgentcore.Runtime.RequestContext
  alias BedrockAgentcore.Runtime.State
  alias BedrockAgentcore.Runtime.Utils

  require Logger

  @type handler :: (map() -> term()) | (map(), RequestContext.t() -> term())

  @type t :: %__MODULE__{
          id: integer(),
          debug: boolean(),
          entrypoint_handler: handler() | nil,
          ping_handler: (-> Models.ping_status() | String.t()) | nil,
          websocket_handler: (term(), RequestContext.t() -> term()) | nil
        }

  defstruct id: nil,
            debug: false,
            entrypoint_handler: nil,
            ping_handler: nil,
            websocket_handler: nil

  @spec new(keyword()) :: t()
  def new(opts \\ []) do
    app = %__MODULE__{
      id: System.unique_integer([:positive]),
      debug: Keyword.get(opts, :debug, false)
    }

    :ok = State.init_app(app.id)
    app
  end

  @spec entrypoint(t(), handler()) :: t()
  def entrypoint(%__MODULE__{} = app, fun) when is_function(fun, 1) or is_function(fun, 2) do
    %{app | entrypoint_handler: fun}
  end

  @spec ping(t(), (-> Models.ping_status() | String.t())) :: t()
  def ping(%__MODULE__{} = app, fun) when is_function(fun, 0), do: %{app | ping_handler: fun}

  @spec websocket(t(), (term(), RequestContext.t() -> term())) :: t()
  def websocket(%__MODULE__{} = app, fun) when is_function(fun, 2),
    do: %{app | websocket_handler: fun}

  @spec async_task(t(), function()) :: function()
  def async_task(%__MODULE__{} = app, fun) when is_function(fun) do
    fn args ->
      task_id = add_async_task(app, function_name(fun))

      try do
        apply(fun, List.wrap(args))
      after
        complete_async_task(app, task_id)
      end
    end
  end

  @spec add_async_task(t(), String.t(), map()) :: integer()
  def add_async_task(%__MODULE__{} = app, name, metadata \\ %{}) do
    State.add_task(app.id, name, metadata)
  end

  @spec complete_async_task(t(), integer()) :: boolean()
  def complete_async_task(%__MODULE__{} = app, task_id) do
    State.complete_task(app.id, task_id)
  end

  @spec get_async_task_info(t()) :: map()
  def get_async_task_info(%__MODULE__{} = app), do: State.task_info(app.id)

  @spec force_ping_status(t(), Models.ping_status()) :: :ok
  def force_ping_status(%__MODULE__{} = app, status) when status in [:healthy, :healthy_busy] do
    State.force_ping_status(app.id, status)
  end

  @spec clear_forced_ping_status(t()) :: :ok
  def clear_forced_ping_status(%__MODULE__{} = app), do: State.clear_forced_ping_status(app.id)

  @spec get_current_ping_status(t()) :: {Models.ping_status(), integer()}
  def get_current_ping_status(%__MODULE__{} = app) do
    custom_status =
      case app.ping_handler do
        nil ->
          nil

        handler ->
          case parse_ping_handler(handler) do
            {:ok, status} -> status
            :error -> nil
          end
      end

    State.ping_status(app.id, custom_status)
  end

  @spec handle_invocation(t(), map(), map() | list(), term()) ::
          {:ok, term()} | {:stream, Enumerable.t()} | {:error, map()}
  def handle_invocation(%__MODULE__{} = app, payload, headers \\ %{}, request \\ nil)
      when is_map(payload) do
    request_context = build_request_context(headers, request)

    if app.debug do
      case handle_task_action(app, payload) do
        {:ok, _} = response -> response
        :no_action -> invoke_handler(app, payload, request_context)
      end
    else
      invoke_handler(app, payload, request_context)
    end
  rescue
    exception ->
      Logger.error("Invocation failed: #{Exception.message(exception)}")
      {:error, %{"error" => Exception.message(exception)}}
  end

  @spec ping_response(t()) :: map()
  def ping_response(%__MODULE__{} = app) do
    {status, last_update} = get_current_ping_status(app)

    %{
      "status" => Models.ping_status_to_string(status),
      "time_of_last_update" => last_update
    }
  end

  @spec run(t(), keyword()) :: {:ok, pid()} | {:error, term()}
  def run(%__MODULE__{} = app, opts \\ []) do
    port = Keyword.get(opts, :port, 8080)
    host = Keyword.get(opts, :host, default_host())

    bandit_opts = [
      plug: {BedrockAgentcore.Runtime.Plug, app: app},
      scheme: :http,
      port: port,
      ip: parse_host(host)
    ]

    Bandit.start_link(bandit_opts)
  end

  @spec to_json(term()) :: String.t()
  def to_json(value) do
    value
    |> safe_json_value()
    |> Jason.encode!()
  end

  @spec sse_encode(term()) :: binary()
  def sse_encode(value) do
    "data: " <> to_json(value) <> "\n\n"
  end

  defp invoke_handler(%__MODULE__{entrypoint_handler: nil}, _payload, _context) do
    {:error, %{"error" => "No entrypoint defined"}}
  end

  defp invoke_handler(
         %__MODULE__{entrypoint_handler: handler},
         payload,
         %RequestContext{} = context
       ) do
    result =
      case :erlang.fun_info(handler, :arity) do
        {:arity, 2} -> handler.(payload, context)
        _ -> handler.(payload)
      end

    case result do
      {:stream, stream} -> {:stream, stream}
      {:async_stream, stream} -> {:stream, stream}
      value -> {:ok, safe_json_value(value)}
    end
  end

  defp parse_ping_handler(handler) do
    case handler.() do
      :healthy -> {:ok, :healthy}
      :healthy_busy -> {:ok, :healthy_busy}
      "Healthy" -> {:ok, :healthy}
      "HealthyBusy" -> {:ok, :healthy_busy}
      _ -> :error
    end
  end

  defp handle_task_action(app, payload) do
    action =
      Map.get(payload, "_agent_core_app_action") || Map.get(payload, :_agent_core_app_action)

    case action do
      nil ->
        :no_action

      "ping_status" ->
        {:ok, ping_response(app)}

      "job_status" ->
        {:ok, get_async_task_info(app)}

      "force_healthy" ->
        :ok = force_ping_status(app, :healthy)
        {:ok, %{"forced_status" => "Healthy"}}

      "force_busy" ->
        :ok = force_ping_status(app, :healthy_busy)
        {:ok, %{"forced_status" => "HealthyBusy"}}

      "clear_forced_status" ->
        :ok = clear_forced_ping_status(app)
        {:ok, %{"forced_status" => "Cleared"}}

      _ ->
        {:error, %{"error" => "Unknown action: #{action}"}}
    end
  end

  defp build_request_context(headers, request) do
    header_map = normalize_headers(headers)

    request_id = Map.get(header_map, String.downcase(Models.request_id_header()), random_id())
    session_id = Map.get(header_map, String.downcase(Models.session_header()))

    BedrockAgentCoreContext.set_request_context(request_id, session_id)

    with token when is_binary(token) <-
           Map.get(header_map, String.downcase(Models.access_token_header())) do
      BedrockAgentCoreContext.set_workload_access_token(token)
    end

    with callback when is_binary(callback) <-
           Map.get(header_map, String.downcase(Models.oauth2_callback_url_header())) do
      BedrockAgentCoreContext.set_oauth2_callback_url(callback)
    end

    request_headers =
      header_map
      |> Enum.filter(fn {key, _value} ->
        key == String.downcase(Models.authorization_header()) or
          String.starts_with?(key, String.downcase(Models.custom_header_prefix()))
      end)
      |> Map.new()

    if map_size(request_headers) > 0 do
      BedrockAgentCoreContext.set_request_headers(request_headers)
    end

    %RequestContext{session_id: session_id, request_headers: request_headers, request: request}
  end

  defp normalize_headers(headers) when is_list(headers) do
    headers
    |> Enum.into(%{})
    |> normalize_headers()
  end

  defp normalize_headers(headers) when is_map(headers) do
    headers
    |> Enum.reduce(%{}, fn {key, value}, acc ->
      Map.put(acc, String.downcase(to_string(key)), to_string(value))
    end)
  end

  defp safe_json_value(value) do
    case Jason.encode(value) do
      {:ok, _} ->
        value

      {:error, _} ->
        value
        |> Utils.convert_complex_objects()
        |> case do
          converted ->
            case Jason.encode(converted) do
              {:ok, _} -> converted
              {:error, _} -> inspect(converted)
            end
        end
    end
  end

  defp parse_host("0.0.0.0"), do: {0, 0, 0, 0}
  defp parse_host("127.0.0.1"), do: {127, 0, 0, 1}

  defp parse_host(host) do
    host
    |> String.split(".")
    |> Enum.map(&String.to_integer/1)
    |> List.to_tuple()
  rescue
    _ -> {127, 0, 0, 1}
  end

  defp default_host do
    if File.exists?("/.dockerenv") or System.get_env("DOCKER_CONTAINER") do
      "0.0.0.0"
    else
      "127.0.0.1"
    end
  end

  defp function_name(fun) do
    case :erlang.fun_info(fun, :name) do
      {:name, name} -> Atom.to_string(name)
      _ -> "anonymous"
    end
  end

  defp random_id do
    :crypto.strong_rand_bytes(16)
    |> Base.encode16(case: :lower)
  end
end
