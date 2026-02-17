defmodule BedrockAgentcore.Runtime.State do
  @moduledoc false

  use Agent

  alias BedrockAgentcore.Runtime.Models

  @type app_state :: %{
          active_tasks: map(),
          forced_ping_status: Models.ping_status() | nil,
          last_status_update_time: pos_integer(),
          last_known_status: Models.ping_status()
        }

  def start_link(_opts) do
    Agent.start_link(fn -> %{} end, name: __MODULE__)
  end

  def init_app(app_id) do
    Agent.update(__MODULE__, fn state ->
      Map.put_new(state, app_id, default_state())
    end)

    :ok
  end

  def add_task(app_id, name, metadata \\ %{}) do
    task_id = System.unique_integer([:positive, :monotonic])

    Agent.update(__MODULE__, fn state ->
      update_in(state, [app_id, :active_tasks], fn tasks ->
        tasks = tasks || %{}

        Map.put(tasks, task_id, %{
          name: name,
          metadata: metadata,
          start_time: System.system_time(:second)
        })
      end)
    end)

    task_id
  end

  def complete_task(app_id, task_id) do
    Agent.get_and_update(__MODULE__, fn state ->
      {task_info, updated} = pop_in(state, [app_id, :active_tasks, task_id])
      {not is_nil(task_info), updated}
    end)
  end

  def task_info(app_id) do
    Agent.get(__MODULE__, fn state ->
      app_state = Map.get(state, app_id, default_state())

      running_jobs =
        app_state.active_tasks
        |> Map.values()
        |> Enum.map(fn task ->
          %{
            "name" => task.name,
            "duration" => max(System.system_time(:second) - task.start_time, 0)
          }
        end)

      %{"active_count" => map_size(app_state.active_tasks), "running_jobs" => running_jobs}
    end)
  end

  def force_ping_status(app_id, status) do
    Agent.update(__MODULE__, fn state ->
      update_in(state, [app_id], fn app_state ->
        app_state = app_state || default_state()

        %{
          app_state
          | forced_ping_status: status,
            last_known_status: status,
            last_status_update_time: now_unix()
        }
      end)
    end)
  end

  def clear_forced_ping_status(app_id) do
    Agent.update(__MODULE__, fn state ->
      update_in(state, [app_id], fn app_state ->
        app_state = app_state || default_state()
        %{app_state | forced_ping_status: nil}
      end)
    end)
  end

  def ping_status(app_id, custom_status \\ nil) do
    Agent.get_and_update(__MODULE__, fn state ->
      app_state = Map.get(state, app_id, default_state())

      current_status =
        cond do
          app_state.forced_ping_status != nil -> app_state.forced_ping_status
          custom_status in [:healthy, :healthy_busy] -> custom_status
          map_size(app_state.active_tasks) > 0 -> :healthy_busy
          true -> :healthy
        end

      updated_state =
        if current_status != app_state.last_known_status do
          %{app_state | last_known_status: current_status, last_status_update_time: now_unix()}
        else
          app_state
        end

      response = {current_status, updated_state.last_status_update_time}
      {response, Map.put(state, app_id, updated_state)}
    end)
  end

  defp default_state do
    %{
      active_tasks: %{},
      forced_ping_status: nil,
      last_status_update_time: now_unix(),
      last_known_status: :healthy
    }
  end

  defp now_unix, do: DateTime.utc_now() |> DateTime.to_unix()
end
