defmodule BedrockAgentcore.Runtime.Utils do
  @moduledoc false

  @max_depth 50

  @spec convert_complex_objects(term(), non_neg_integer()) :: term()
  def convert_complex_objects(obj, depth \\ 0)

  def convert_complex_objects(_obj, depth) when depth > @max_depth, do: "<too_deep>"

  def convert_complex_objects(%_{} = struct, depth) do
    struct
    |> Map.from_struct()
    |> convert_complex_objects(depth + 1)
  end

  def convert_complex_objects(map, depth) when is_map(map) do
    map
    |> Enum.map(fn {k, v} -> {k, convert_complex_objects(v, depth + 1)} end)
    |> Map.new()
  end

  def convert_complex_objects(list, depth) when is_list(list) do
    Enum.map(list, &convert_complex_objects(&1, depth + 1))
  end

  def convert_complex_objects(tuple, depth) when is_tuple(tuple) do
    tuple
    |> Tuple.to_list()
    |> Enum.map(&convert_complex_objects(&1, depth + 1))
  end

  def convert_complex_objects(value, _depth), do: value
end
