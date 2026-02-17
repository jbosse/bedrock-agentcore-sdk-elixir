defmodule BedrockAgentcore.Memory.Client do
  @moduledoc "High-level Memory client for AgentCore control and data plane operations."

  alias BedrockAgentcore.Aws.Client, as: AwsClient
  alias BedrockAgentcore.Endpoints

  @default_wait_seconds 300
  @default_poll_interval 10

  @type t :: %__MODULE__{
          region: String.t(),
          integration_source: String.t() | nil,
          aws_opts: keyword()
        }
  defstruct [:region, :integration_source, aws_opts: []]

  @spec new(String.t() | nil, keyword()) :: t()
  def new(region \\ nil, opts \\ []) do
    %__MODULE__{
      region: Endpoints.resolve_region(region),
      integration_source: Keyword.get(opts, :integration_source),
      aws_opts: Keyword.drop(opts, [:integration_source])
    }
  end

  @spec create_memory(t(), keyword()) :: {:ok, map()} | {:error, term()}
  def create_memory(%__MODULE__{} = client, opts) do
    params = %{
      "name" => Keyword.fetch!(opts, :name),
      "eventExpiryDuration" => Keyword.get(opts, :event_expiry_days, 90),
      "memoryStrategies" => add_default_namespaces(Keyword.get(opts, :strategies, [])),
      "clientToken" => random_id()
    }

    params =
      params
      |> maybe_put("description", Keyword.get(opts, :description))
      |> maybe_put("memoryExecutionRoleArn", Keyword.get(opts, :memory_execution_role_arn))

    with {:ok, response} <- AwsClient.invoke(:create_memory, params, request_opts(client)) do
      memory = response["memory"] || response
      {:ok, normalize_memory_response(memory)}
    end
  end

  @spec create_or_get_memory(t(), keyword()) :: {:ok, map()} | {:error, term()}
  def create_or_get_memory(%__MODULE__{} = client, opts) do
    case create_memory_and_wait(client, opts) do
      {:ok, memory} ->
        {:ok, memory}

      {:error, {:http_error, _status, body}} ->
        if already_exists_error?(body) do
          with {:ok, response} <- list_memories(client, max_results: 100),
               memory when is_map(memory) <-
                 find_memory_by_name(response, Keyword.fetch!(opts, :name)) do
            {:ok, memory}
          else
            _ -> {:error, :memory_already_exists_but_not_found}
          end
        else
          {:error, {:http_error, 400, body}}
        end

      other ->
        other
    end
  end

  @spec create_memory_and_wait(t(), keyword()) :: {:ok, map()} | {:error, term()}
  def create_memory_and_wait(%__MODULE__{} = client, opts) do
    max_wait = Keyword.get(opts, :max_wait, @default_wait_seconds)
    poll_interval = Keyword.get(opts, :poll_interval, @default_poll_interval)

    with {:ok, memory} <- create_memory(client, opts),
         memory_id when is_binary(memory_id) <- memory["memoryId"] || memory["id"] do
      wait_for_memory_status(client, memory_id, "ACTIVE", max_wait, poll_interval)
    else
      nil -> {:error, :missing_memory_id}
      error -> error
    end
  end

  @spec get_memory(t(), String.t()) :: {:ok, map()} | {:error, term()}
  def get_memory(%__MODULE__{} = client, memory_id) do
    with {:ok, response} <-
           AwsClient.invoke(:get_memory, %{"memoryId" => memory_id}, request_opts(client)) do
      {:ok, normalize_memory_response(response["memory"] || response)}
    end
  end

  @spec list_memories(t(), keyword()) :: {:ok, map()} | {:error, term()}
  def list_memories(%__MODULE__{} = client, opts \\ []) do
    params =
      %{}
      |> maybe_put("maxResults", Keyword.get(opts, :max_results))
      |> maybe_put("nextToken", Keyword.get(opts, :next_token))

    AwsClient.invoke(:list_memories, params, request_opts(client))
  end

  @spec update_memory(t(), String.t(), map()) :: {:ok, map()} | {:error, term()}
  def update_memory(%__MODULE__{} = client, memory_id, params) when is_map(params) do
    request_params = Map.put(params, "memoryId", memory_id)

    with {:ok, response} <- AwsClient.invoke(:update_memory, request_params, request_opts(client)) do
      {:ok, normalize_memory_response(response["memory"] || response)}
    end
  end

  @spec delete_memory(t(), String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def delete_memory(%__MODULE__{} = client, memory_id, opts \\ []) do
    params = %{
      "memoryId" => memory_id,
      "clientToken" => Keyword.get(opts, :client_token, random_id())
    }

    AwsClient.invoke(:delete_memory, params, request_opts(client))
  end

  @spec get_memory_status(t(), String.t()) :: {:ok, String.t()} | {:error, term()}
  def get_memory_status(%__MODULE__{} = client, memory_id) do
    with {:ok, memory} <- get_memory(client, memory_id) do
      {:ok, memory["status"] || "UNKNOWN"}
    end
  end

  @spec retrieve_memories(t(), String.t(), String.t(), String.t(), keyword()) ::
          {:ok, [map()]} | {:error, term()}
  def retrieve_memories(%__MODULE__{} = client, memory_id, namespace, query, opts \\ []) do
    if String.contains?(namespace, "*") do
      {:ok, []}
    else
      params = %{
        "memoryId" => memory_id,
        "namespace" => namespace,
        "searchCriteria" => %{"searchQuery" => query, "topK" => Keyword.get(opts, :top_k, 3)}
      }

      with {:ok, response} <-
             AwsClient.invoke(:retrieve_memory_records, params, request_opts(client)) do
        {:ok, Map.get(response, "memoryRecordSummaries", [])}
      end
    end
  end

  @spec create_event(t(), map()) :: {:ok, map()} | {:error, term()}
  def create_event(%__MODULE__{} = client, params) when is_map(params) do
    AwsClient.invoke(:create_event, params, request_opts(client))
  end

  @spec get_event(t(), String.t(), String.t()) :: {:ok, map()} | {:error, term()}
  def get_event(%__MODULE__{} = client, memory_id, event_id) do
    AwsClient.invoke(
      :get_event,
      %{"memoryId" => memory_id, "eventId" => event_id},
      request_opts(client)
    )
  end

  @spec list_events(t(), map()) :: {:ok, map()} | {:error, term()}
  def list_events(%__MODULE__{} = client, params) when is_map(params) do
    AwsClient.invoke(:list_events, params, request_opts(client))
  end

  @spec delete_event(t(), String.t(), String.t()) :: {:ok, map()} | {:error, term()}
  def delete_event(%__MODULE__{} = client, memory_id, event_id) do
    AwsClient.invoke(
      :delete_event,
      %{"memoryId" => memory_id, "eventId" => event_id},
      request_opts(client)
    )
  end

  @spec list_memory_records(t(), map()) :: {:ok, map()} | {:error, term()}
  def list_memory_records(%__MODULE__{} = client, params) when is_map(params) do
    AwsClient.invoke(:list_memory_records, params, request_opts(client))
  end

  @spec get_memory_record(t(), String.t(), String.t()) :: {:ok, map()} | {:error, term()}
  def get_memory_record(%__MODULE__{} = client, memory_id, record_id) do
    AwsClient.invoke(
      :get_memory_record,
      %{"memoryId" => memory_id, "memoryRecordId" => record_id},
      request_opts(client)
    )
  end

  @spec delete_memory_record(t(), String.t(), String.t()) :: {:ok, map()} | {:error, term()}
  def delete_memory_record(%__MODULE__{} = client, memory_id, record_id) do
    AwsClient.invoke(
      :delete_memory_record,
      %{"memoryId" => memory_id, "memoryRecordId" => record_id},
      request_opts(client)
    )
  end

  @spec invoke_data_plane(t(), atom(), map()) :: {:ok, map()} | {:error, term()}
  def invoke_data_plane(%__MODULE__{} = client, operation, params) do
    AwsClient.invoke(operation, params, request_opts(client))
  end

  @spec invoke_control_plane(t(), atom(), map()) :: {:ok, map()} | {:error, term()}
  def invoke_control_plane(%__MODULE__{} = client, operation, params) do
    AwsClient.invoke(operation, params, request_opts(client))
  end

  defp wait_for_memory_status(client, memory_id, expected_status, max_wait, poll_interval) do
    start_time = System.system_time(:second)

    Stream.iterate(0, &(&1 + poll_interval))
    |> Enum.reduce_while({:error, :timeout}, fn _elapsed, _acc ->
      case get_memory_status(client, memory_id) do
        {:ok, ^expected_status} ->
          {:halt, get_memory(client, memory_id)}

        {:ok, "FAILED"} ->
          {:halt, {:error, :memory_creation_failed}}

        {:ok, _status} ->
          if System.system_time(:second) - start_time >= max_wait do
            {:halt, {:error, :memory_activation_timeout}}
          else
            Process.sleep(poll_interval * 1000)
            {:cont, {:error, :waiting}}
          end

        {:error, _} = error ->
          {:halt, error}
      end
    end)
  end

  defp normalize_memory_response(memory) when is_map(memory) do
    memory
    |> maybe_copy("strategies", "memoryStrategies")
    |> maybe_copy("memoryStrategies", "strategies")
    |> maybe_copy("strategyId", "memoryStrategyId")
    |> maybe_copy("memoryStrategyId", "strategyId")
    |> maybe_copy("id", "memoryId")
    |> maybe_copy("memoryId", "id")
  end

  defp normalize_memory_response(memory), do: memory

  defp maybe_copy(map, from_key, to_key) do
    case {Map.get(map, from_key), Map.has_key?(map, to_key)} do
      {nil, _} -> map
      {_value, true} -> map
      {value, false} -> Map.put(map, to_key, value)
    end
  end

  defp add_default_namespaces(strategies) when is_list(strategies) do
    Enum.map(strategies, fn strategy ->
      case strategy do
        %{"namespaces" => _} -> strategy
        %{namespaces: _} -> strategy
        _ -> strategy
      end
    end)
  end

  defp add_default_namespaces(other), do: other

  defp already_exists_error?(body) when is_map(body) do
    body_string = inspect(body)
    String.contains?(body_string, "already exists")
  end

  defp already_exists_error?(_), do: false

  defp find_memory_by_name(response, name) do
    response
    |> Map.get("memories", [])
    |> Enum.find(fn memory ->
      memory_name = memory["name"] || memory["id"] || ""
      String.starts_with?(memory_name, name)
    end)
  end

  defp request_opts(%__MODULE__{} = client) do
    client.aws_opts
    |> Keyword.put_new(:region, client.region)
    |> Keyword.put_new(:integration_source, client.integration_source)
  end

  defp random_id do
    :crypto.strong_rand_bytes(16)
    |> Base.encode16(case: :lower)
  end

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)
end
