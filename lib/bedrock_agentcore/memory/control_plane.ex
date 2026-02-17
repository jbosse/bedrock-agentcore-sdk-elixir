defmodule BedrockAgentcore.Memory.ControlPlaneClient do
  @moduledoc "Simplified Memory control plane operations."

  alias BedrockAgentcore.Memory.Client

  @type t :: %__MODULE__{client: Client.t(), environment: String.t()}
  defstruct [:client, environment: "prod"]

  @spec new(keyword()) :: t()
  def new(opts \\ []) do
    region = Keyword.get(opts, :region_name, Keyword.get(opts, :region))

    %__MODULE__{
      client: Client.new(region, opts),
      environment: Keyword.get(opts, :environment, "prod")
    }
  end

  @spec create_memory(t(), keyword()) :: {:ok, map()} | {:error, term()}
  def create_memory(%__MODULE__{client: client}, opts) do
    if Keyword.get(opts, :wait_for_active, false) do
      Client.create_memory_and_wait(client, opts)
    else
      Client.create_memory(client, opts)
    end
  end

  @spec get_memory(t(), String.t()) :: {:ok, map()} | {:error, term()}
  def get_memory(%__MODULE__{client: client}, memory_id), do: Client.get_memory(client, memory_id)

  @spec list_memories(t(), keyword()) :: {:ok, map()} | {:error, term()}
  def list_memories(%__MODULE__{client: client}, opts \\ []),
    do: Client.list_memories(client, opts)

  @spec update_memory(t(), String.t(), map(), keyword()) :: {:ok, map()} | {:error, term()}
  def update_memory(%__MODULE__{client: client}, memory_id, params, opts \\ []) do
    result = Client.update_memory(client, memory_id, params)

    if Keyword.get(opts, :wait_for_active, false) do
      wait_for_status(
        client,
        memory_id,
        "ACTIVE",
        Keyword.get(opts, :max_wait, 300),
        Keyword.get(opts, :poll_interval, 10)
      )
    else
      result
    end
  end

  @spec delete_memory(t(), String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def delete_memory(%__MODULE__{client: client}, memory_id, opts \\ []) do
    with {:ok, response} <- Client.delete_memory(client, memory_id, opts) do
      if Keyword.get(opts, :wait_for_deletion, false) do
        wait_for_deletion(
          client,
          memory_id,
          Keyword.get(opts, :max_wait, 300),
          Keyword.get(opts, :poll_interval, 10),
          response
        )
      else
        {:ok, response}
      end
    end
  end

  @spec wait_for_status(Client.t(), String.t(), String.t(), integer(), integer()) ::
          {:ok, map()} | {:error, term()}
  def wait_for_status(client, memory_id, target_status, max_wait, poll_interval) do
    started_at = System.system_time(:second)

    Stream.iterate(0, &(&1 + poll_interval))
    |> Enum.reduce_while({:error, :timeout}, fn _step, _acc ->
      case Client.get_memory_status(client, memory_id) do
        {:ok, ^target_status} ->
          {:halt, Client.get_memory(client, memory_id)}

        {:ok, _status} ->
          if System.system_time(:second) - started_at >= max_wait do
            {:halt, {:error, :timeout}}
          else
            Process.sleep(poll_interval * 1000)
            {:cont, {:error, :waiting}}
          end

        {:error, _} = error ->
          {:halt, error}
      end
    end)
  end

  defp wait_for_deletion(client, memory_id, max_wait, poll_interval, response) do
    started_at = System.system_time(:second)

    Stream.iterate(0, &(&1 + poll_interval))
    |> Enum.reduce_while({:ok, response}, fn _step, _acc ->
      case Client.get_memory(client, memory_id) do
        {:ok, _memory} ->
          if System.system_time(:second) - started_at >= max_wait do
            {:halt, {:error, :timeout}}
          else
            Process.sleep(poll_interval * 1000)
            {:cont, {:ok, response}}
          end

        {:error, _reason} ->
          {:halt, {:ok, response}}
      end
    end)
  end
end
