defmodule BedrockAgentcore.Memory.Models.DictWrapper do
  @moduledoc false

  defstruct [:data]

  @type t :: %__MODULE__{data: map()}

  @spec new(map()) :: t()
  def new(data) when is_map(data), do: %__MODULE__{data: data}

  @spec get(t(), String.t() | atom(), term()) :: term()
  def get(%__MODULE__{data: data}, key, default \\ nil) do
    Map.get(data, key) || Map.get(data, to_string(key), default)
  end

  @spec to_map(t()) :: map()
  def to_map(%__MODULE__{data: data}), do: data
end
