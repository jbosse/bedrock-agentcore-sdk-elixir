defmodule BedrockAgentcore.Memory.Models.Filters do
  @moduledoc false

  @type operator :: :equals_to | :exists | :not_exists

  @spec string_value(String.t()) :: map()
  def string_value(value), do: %{"stringValue" => value}

  @spec left_expression(String.t()) :: map()
  def left_expression(key), do: %{"metadataKey" => key}

  @spec right_expression(String.t()) :: map()
  def right_expression(value), do: %{"metadataValue" => string_value(value)}

  @spec build_expression(map(), operator(), map() | nil) :: map()
  def build_expression(left_operand, operator, right_operand \\ nil) do
    base = %{"left" => left_operand, "operator" => operator_to_string(operator)}

    if is_nil(right_operand) do
      base
    else
      Map.put(base, "right", right_operand)
    end
  end

  defp operator_to_string(:equals_to), do: "EQUALS_TO"
  defp operator_to_string(:exists), do: "EXISTS"
  defp operator_to_string(:not_exists), do: "NOT_EXISTS"
end
