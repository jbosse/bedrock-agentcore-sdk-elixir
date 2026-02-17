defmodule BedrockAgentcore.Memory.Constants do
  @moduledoc false

  @type strategy_type :: :semantic | :summary | :user_preference | :episodic | :custom
  @type memory_status :: :creating | :active | :failed | :updating | :deleting

  @strategy_type_values %{
    semantic: "semanticMemoryStrategy",
    summary: "summaryMemoryStrategy",
    user_preference: "userPreferenceMemoryStrategy",
    episodic: "episodicMemoryStrategy",
    custom: "customMemoryStrategy"
  }

  @default_namespaces %{
    semantic: ["/strategies/{memoryStrategyId}/actors/{actorId}/"],
    summary: ["/strategies/{memoryStrategyId}/actors/{actorId}/sessions/{sessionId}/"],
    user_preference: ["/strategies/{memoryStrategyId}/actors/{actorId}/"],
    episodic: ["/strategies/{memoryStrategyId}/actors/{actorId}/sessions/{sessionId}/"]
  }

  def strategy_type_values, do: @strategy_type_values
  def default_namespaces, do: @default_namespaces

  defmodule ConversationalMessage do
    @enforce_keys [:text, :role]
    defstruct [:text, :role]

    @type role :: :user | :assistant | :tool | :other
    @type t :: %__MODULE__{text: String.t(), role: role()}

    @spec new(String.t(), role()) :: t()
    def new(text, role) when role in [:user, :assistant, :tool, :other],
      do: %__MODULE__{text: text, role: role}
  end

  defmodule BlobMessage do
    defstruct [:data]
    @type t :: %__MODULE__{data: term()}
  end

  defmodule RetrievalConfig do
    @enforce_keys [:top_k, :relevance_score]
    defstruct top_k: 10, relevance_score: 0.0, strategy_id: nil, retrieval_query: nil

    @type t :: %__MODULE__{
            top_k: integer(),
            relevance_score: float(),
            strategy_id: String.t() | nil,
            retrieval_query: String.t() | nil
          }

    @spec new(keyword()) :: t()
    def new(opts \\ []) do
      config = %__MODULE__{
        top_k: Keyword.get(opts, :top_k, 10),
        relevance_score: Keyword.get(opts, :relevance_score, 0.0),
        strategy_id: Keyword.get(opts, :strategy_id),
        retrieval_query: Keyword.get(opts, :retrieval_query)
      }

      validate!(config)
      config
    end

    @spec to_map(t()) :: map()
    def to_map(%__MODULE__{} = config) do
      %{
        "topK" => config.top_k,
        "relevanceScore" => config.relevance_score
      }
      |> maybe_put("strategyId", config.strategy_id)
      |> maybe_put("retrievalQuery", config.retrieval_query)
    end

    defp validate!(%__MODULE__{top_k: top_k, relevance_score: relevance_score}) do
      if top_k < 1 or top_k > 100 do
        raise ArgumentError, "top_k must be between 1 and 100"
      end

      if relevance_score < 0.0 or relevance_score > 1.0 do
        raise ArgumentError, "relevance_score must be between 0.0 and 1.0"
      end
    end

    defp maybe_put(map, _key, nil), do: map
    defp maybe_put(map, key, value), do: Map.put(map, key, value)
  end
end
