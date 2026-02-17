defmodule BedrockAgentcore.Services.Identity.TokenPoller do
  @moduledoc false

  @callback poll_for_token(String.t(), (-> String.t() | nil), keyword()) ::
              {:ok, String.t()} | {:error, term()}
end

defmodule BedrockAgentcore.Services.Identity.DefaultTokenPoller do
  @moduledoc false

  @behaviour BedrockAgentcore.Services.Identity.TokenPoller

  @default_polling_interval_seconds 5
  @default_polling_timeout_seconds 600

  @impl true
  def poll_for_token(auth_url, poll_fun, opts \\ []) when is_function(poll_fun, 0) do
    interval = Keyword.get(opts, :polling_interval_seconds, @default_polling_interval_seconds)
    timeout = Keyword.get(opts, :polling_timeout_seconds, @default_polling_timeout_seconds)

    deadline = System.monotonic_time(:second) + timeout
    do_poll(auth_url, poll_fun, interval, deadline)
  end

  defp do_poll(auth_url, poll_fun, interval, deadline) do
    if System.monotonic_time(:second) >= deadline do
      {:error, :polling_timed_out}
    else
      Process.sleep(interval * 1000)

      case poll_fun.() do
        token when is_binary(token) and token != "" -> {:ok, token}
        _ -> do_poll(auth_url, poll_fun, interval, deadline)
      end
    end
  end
end
