defmodule BedrockAgentcore.Runtime.Plug do
  @moduledoc false

  use Plug.Router

  alias BedrockAgentcore.Runtime.App

  plug(:match)

  plug(Plug.Parsers,
    parsers: [:json],
    pass: ["application/json"],
    json_decoder: Jason
  )

  plug(:dispatch)

  @impl true
  def init(opts), do: opts

  post "/invocations" do
    app = conn.private[:bedrock_agentcore_app]

    case App.handle_invocation(app, conn.body_params, conn.req_headers, conn) do
      {:ok, payload} ->
        conn
        |> put_resp_content_type("application/json")
        |> send_resp(200, App.to_json(payload))

      {:stream, enumerable} ->
        conn =
          conn
          |> put_resp_content_type("text/event-stream")
          |> send_chunked(200)

        Enum.reduce_while(enumerable, conn, fn event, conn_acc ->
          case Plug.Conn.chunk(conn_acc, App.sse_encode(event)) do
            {:ok, conn_next} -> {:cont, conn_next}
            {:error, _reason} = error -> {:halt, error}
          end
        end)

      {:error, payload} ->
        conn
        |> put_resp_content_type("application/json")
        |> send_resp(500, App.to_json(payload))
    end
  end

  get "/ping" do
    app = conn.private[:bedrock_agentcore_app]

    conn
    |> put_resp_content_type("application/json")
    |> send_resp(200, App.to_json(App.ping_response(app)))
  end

  match _ do
    send_resp(conn, 404, "Not Found")
  end

  @impl true
  def call(conn, opts) do
    app = Keyword.fetch!(opts, :app)
    conn = Plug.Conn.put_private(conn, :bedrock_agentcore_app, app)
    super(conn, opts)
  end
end
