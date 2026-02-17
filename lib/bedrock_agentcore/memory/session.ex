defmodule BedrockAgentcore.Memory.SessionManager do
  @moduledoc "Session manager for AgentCore Memory data plane operations."

  alias BedrockAgentcore.Memory.Client
  alias BedrockAgentcore.Memory.Constants.BlobMessage
  alias BedrockAgentcore.Memory.Constants.ConversationalMessage

  @type t :: %__MODULE__{memory_id: String.t(), client: Client.t()}
  defstruct [:memory_id, :client]

  @spec new(String.t(), keyword()) :: t()
  def new(memory_id, opts \\ []) do
    region = Keyword.get(opts, :region_name, Keyword.get(opts, :region))
    client = Client.new(region, opts)
    %__MODULE__{memory_id: memory_id, client: client}
  end

  @spec process_turn_with_llm(
          t(),
          String.t(),
          String.t(),
          String.t(),
          function(),
          map() | nil,
          map() | nil,
          DateTime.t() | nil
        ) ::
          {:ok, {[map()], String.t(), map()}} | {:error, term()}
  def process_turn_with_llm(
        %__MODULE__{} = manager,
        actor_id,
        session_id,
        user_input,
        llm_callback,
        retrieval_config \\ nil,
        metadata \\ nil,
        event_timestamp \\ nil
      )
      when is_function(llm_callback, 2) do
    with {:ok, memories} <-
           retrieve_memories_for_llm(manager, actor_id, session_id, user_input, retrieval_config),
         response when is_binary(response) <- llm_callback.(user_input, memories),
         {:ok, event} <-
           add_turns(
             manager,
             actor_id,
             session_id,
             [
               ConversationalMessage.new(user_input, :user),
               ConversationalMessage.new(response, :assistant)
             ],
             nil,
             metadata,
             event_timestamp
           ) do
      {:ok, {memories, response, event}}
    else
      false -> {:error, :llm_callback_must_return_string}
      {:error, _} = error -> error
      other -> {:error, {:invalid_llm_response, other}}
    end
  end

  @spec add_turns(
          t(),
          String.t(),
          String.t(),
          [ConversationalMessage.t() | BlobMessage.t()],
          map() | nil,
          map() | nil,
          DateTime.t() | nil
        ) ::
          {:ok, map()} | {:error, term()}
  def add_turns(
        %__MODULE__{} = manager,
        actor_id,
        session_id,
        messages,
        branch \\ nil,
        metadata \\ nil,
        event_timestamp \\ nil
      ) do
    if messages == [] do
      {:error, :at_least_one_message_required}
    else
      payload = Enum.map(messages, &message_to_payload_item/1)

      params =
        %{
          "memoryId" => manager.memory_id,
          "actorId" => actor_id,
          "sessionId" => session_id,
          "eventTimestamp" => DateTime.to_iso8601(event_timestamp || DateTime.utc_now()),
          "payload" => payload
        }
        |> maybe_put("branch", branch)
        |> maybe_put("metadata", metadata)

      with {:ok, response} <- Client.create_event(manager.client, params) do
        {:ok, response["event"] || response}
      end
    end
  rescue
    error in ArgumentError -> {:error, error}
  end

  @spec fork_conversation(
          t(),
          String.t(),
          String.t(),
          String.t(),
          String.t(),
          [ConversationalMessage.t() | BlobMessage.t()],
          map() | nil,
          DateTime.t() | nil
        ) ::
          {:ok, map()} | {:error, term()}
  def fork_conversation(
        %__MODULE__{} = manager,
        actor_id,
        session_id,
        root_event_id,
        branch_name,
        messages,
        metadata \\ nil,
        event_timestamp \\ nil
      ) do
    add_turns(
      manager,
      actor_id,
      session_id,
      messages,
      %{"rootEventId" => root_event_id, "name" => branch_name},
      metadata,
      event_timestamp
    )
  end

  @spec list_events(t(), String.t(), String.t(), keyword()) :: {:ok, [map()]} | {:error, term()}
  def list_events(%__MODULE__{} = manager, actor_id, session_id, opts \\ []) do
    params =
      %{
        "memoryId" => manager.memory_id,
        "actorId" => actor_id,
        "sessionId" => session_id,
        "maxResults" => Keyword.get(opts, :max_results, 100),
        "includePayloads" => Keyword.get(opts, :include_payload, true)
      }
      |> maybe_put("nextToken", Keyword.get(opts, :next_token))
      |> maybe_put_filter(opts)

    with {:ok, response} <- Client.list_events(manager.client, params) do
      {:ok, response["events"] || []}
    end
  end

  @spec get_event(t(), String.t(), String.t(), String.t()) :: {:ok, map()} | {:error, term()}
  def get_event(%__MODULE__{} = manager, actor_id, session_id, event_id) do
    params = %{
      "memoryId" => manager.memory_id,
      "actorId" => actor_id,
      "sessionId" => session_id,
      "eventId" => event_id
    }

    with {:ok, response} <- Client.get_event(manager.client, manager.memory_id, event_id) do
      {:ok, response["event"] || response}
    else
      {:error, _} ->
        # fallback to explicit params in case service requires actor/session in query
        Client.invoke_data_plane(manager.client, :get_event, params)
    end
  end

  @spec delete_event(t(), String.t(), String.t(), String.t()) :: {:ok, map()} | {:error, term()}
  def delete_event(%__MODULE__{} = manager, actor_id, session_id, event_id) do
    params = %{
      "memoryId" => manager.memory_id,
      "actorId" => actor_id,
      "sessionId" => session_id,
      "eventId" => event_id
    }

    Client.invoke_data_plane(manager.client, :delete_event, params)
  end

  @spec search_long_term_memories(t(), String.t(), keyword()) :: {:ok, [map()]} | {:error, term()}
  def search_long_term_memories(%__MODULE__{} = manager, query, opts) do
    params = %{
      "memoryId" => manager.memory_id,
      "namespace" => Keyword.fetch!(opts, :namespace_prefix),
      "searchCriteria" =>
        %{"searchQuery" => query, "topK" => Keyword.get(opts, :top_k, 3)}
        |> maybe_put("strategyId", Keyword.get(opts, :strategy_id)),
      "maxResults" => Keyword.get(opts, :max_results, 20)
    }

    with {:ok, response} <-
           Client.invoke_data_plane(manager.client, :retrieve_memory_records, params) do
      {:ok, response["memoryRecordSummaries"] || []}
    end
  end

  @spec list_long_term_memory_records(t(), String.t(), keyword()) ::
          {:ok, [map()]} | {:error, term()}
  def list_long_term_memory_records(%__MODULE__{} = manager, namespace_prefix, opts \\ []) do
    params =
      %{
        "memoryId" => manager.memory_id,
        "namespace" => namespace_prefix,
        "maxResults" => Keyword.get(opts, :max_results, 10)
      }
      |> maybe_put("memoryStrategyId", Keyword.get(opts, :strategy_id))

    with {:ok, response} <- Client.list_memory_records(manager.client, params) do
      records = response["memoryRecords"] || response["memoryRecordSummaries"] || []
      {:ok, records}
    end
  end

  @spec list_actors(t()) :: {:ok, [map()]} | {:error, term()}
  def list_actors(%__MODULE__{} = manager) do
    with {:ok, response} <-
           Client.invoke_data_plane(manager.client, :list_actors, %{
             "memoryId" => manager.memory_id
           }) do
      {:ok, response["actorSummaries"] || []}
    end
  end

  @spec get_memory_record(t(), String.t()) :: {:ok, map()} | {:error, term()}
  def get_memory_record(%__MODULE__{} = manager, record_id) do
    Client.get_memory_record(manager.client, manager.memory_id, record_id)
  end

  @spec delete_memory_record(t(), String.t()) :: {:ok, map()} | {:error, term()}
  def delete_memory_record(%__MODULE__{} = manager, record_id) do
    Client.delete_memory_record(manager.client, manager.memory_id, record_id)
  end

  @spec list_actor_sessions(t(), String.t()) :: {:ok, [map()]} | {:error, term()}
  def list_actor_sessions(%__MODULE__{} = manager, actor_id) do
    with {:ok, response} <-
           Client.invoke_data_plane(manager.client, :list_sessions, %{
             "memoryId" => manager.memory_id,
             "actorId" => actor_id
           }) do
      {:ok, response["sessionSummaries"] || []}
    end
  end

  @spec create_memory_session(t(), String.t(), String.t() | nil) ::
          BedrockAgentcore.Memory.MemorySession.t()
  def create_memory_session(%__MODULE__{} = manager, actor_id, session_id \\ nil) do
    BedrockAgentcore.Memory.MemorySession.new(manager, actor_id, session_id || random_id())
  end

  defp retrieve_memories_for_llm(
         %__MODULE__{} = _manager,
         _actor_id,
         _session_id,
         _user_input,
         retrieval_config
       )
       when retrieval_config in [nil, %{}] do
    {:ok, []}
  end

  defp retrieve_memories_for_llm(
         %__MODULE__{} = manager,
         actor_id,
         session_id,
         user_input,
         retrieval_config
       )
       when is_map(retrieval_config) do
    retrieval_config
    |> Enum.reduce_while({:ok, []}, fn {namespace_template, config}, {:ok, acc} ->
      resolved_namespace =
        namespace_template
        |> String.replace("{actorId}", actor_id)
        |> String.replace("{sessionId}", session_id)
        |> String.replace("{strategyId}", config.strategy_id || "")

      query =
        if config.retrieval_query, do: "#{config.retrieval_query} #{user_input}", else: user_input

      with {:ok, records} <-
             search_long_term_memories(
               manager,
               query,
               namespace_prefix: resolved_namespace,
               top_k: config.top_k,
               strategy_id: config.strategy_id
             ) do
        filtered =
          Enum.filter(records, fn record ->
            relevance = Map.get(record, "relevanceScore", config.relevance_score)
            relevance >= config.relevance_score
          end)

        {:cont, {:ok, acc ++ filtered}}
      else
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp message_to_payload_item(%ConversationalMessage{text: text, role: role}) do
    %{
      "conversational" => %{
        "content" => %{"text" => text},
        "role" => role_to_string(role)
      }
    }
  end

  defp message_to_payload_item(%BlobMessage{data: data}), do: %{"blob" => data}

  defp message_to_payload_item(other) do
    raise ArgumentError, "Unsupported message type: #{inspect(other)}"
  end

  defp role_to_string(:user), do: "USER"
  defp role_to_string(:assistant), do: "ASSISTANT"
  defp role_to_string(:tool), do: "TOOL"
  defp role_to_string(:other), do: "OTHER"

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)

  defp maybe_put_filter(map, opts) do
    filter = %{}

    filter =
      maybe_put_branch(
        filter,
        Keyword.get(opts, :branch_name),
        Keyword.get(opts, :include_parent_branches, false)
      )

    filter = maybe_put(filter, "eventMetadata", Keyword.get(opts, :event_metadata))

    if map_size(filter) == 0 do
      map
    else
      Map.put(map, "filter", filter)
    end
  end

  defp maybe_put_branch(filter, nil, _include_parent), do: filter
  defp maybe_put_branch(filter, "main", _include_parent), do: filter

  defp maybe_put_branch(filter, branch_name, include_parent) do
    Map.put(filter, "branch", %{"name" => branch_name, "includeParentBranches" => include_parent})
  end

  defp random_id do
    :crypto.strong_rand_bytes(16)
    |> Base.encode16(case: :lower)
  end
end

defmodule BedrockAgentcore.Memory.MemorySession do
  @moduledoc false

  alias BedrockAgentcore.Memory.SessionManager

  defstruct [:manager, :memory_id, :actor_id, :session_id]

  @type t :: %__MODULE__{
          manager: SessionManager.t(),
          memory_id: String.t(),
          actor_id: String.t(),
          session_id: String.t()
        }

  @spec new(SessionManager.t(), String.t(), String.t()) :: t()
  def new(%SessionManager{} = manager, actor_id, session_id) do
    %__MODULE__{
      manager: manager,
      memory_id: manager.memory_id,
      actor_id: actor_id,
      session_id: session_id
    }
  end

  def add_turns(
        %__MODULE__{} = session,
        messages,
        branch \\ nil,
        metadata \\ nil,
        event_timestamp \\ nil
      ) do
    SessionManager.add_turns(
      session.manager,
      session.actor_id,
      session.session_id,
      messages,
      branch,
      metadata,
      event_timestamp
    )
  end

  def fork_conversation(
        %__MODULE__{} = session,
        root_event_id,
        branch_name,
        messages,
        metadata \\ nil,
        event_timestamp \\ nil
      ) do
    SessionManager.fork_conversation(
      session.manager,
      session.actor_id,
      session.session_id,
      root_event_id,
      branch_name,
      messages,
      metadata,
      event_timestamp
    )
  end

  def process_turn_with_llm(
        %__MODULE__{} = session,
        user_input,
        llm_callback,
        retrieval_config,
        metadata \\ nil,
        event_timestamp \\ nil
      ) do
    SessionManager.process_turn_with_llm(
      session.manager,
      session.actor_id,
      session.session_id,
      user_input,
      llm_callback,
      retrieval_config,
      metadata,
      event_timestamp
    )
  end
end

defmodule BedrockAgentcore.Memory.Actor do
  @moduledoc false

  defstruct [:actor_id, :memory_id]

  @type t :: %__MODULE__{actor_id: String.t(), memory_id: String.t()}
end
