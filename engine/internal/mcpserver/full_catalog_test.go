package mcpserver

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/rscholant/meu-mac-mcp/engine/internal/identity"
	"github.com/rscholant/meu-mac-mcp/engine/internal/integrations"
	"github.com/rscholant/meu-mac-mcp/engine/internal/tools"
)

func TestFullCatalogAdvertisesOAuth(t *testing.T) {
	dir := filepath.Join(t.TempDir(), "private")
	if err := os.Mkdir(dir, 0700); err != nil {
		t.Fatal(err)
	}
	store, err := identity.OpenStore(filepath.Join(dir, "clients.json"))
	if err != nil {
		t.Fatal(err)
	}
	client, key, err := store.CreateClient("ChatGPT")
	if err != nil {
		t.Fatal(err)
	}
	registry := tools.NewRegistry()
	integrations.Register(registry, integrations.Deps{})
	server := &Server{Store: store, Executor: &tools.Executor{Registry: registry, Store: store}}
	initial := catalogOAuth(t, server, key)
	if len(initial) != 2 {
		t.Fatalf("ungranted remote client must discover the two gateway tools, got %d", len(initial))
	}
	for _, integration := range identity.AllIntegrations {
		if err := store.SetIntegrationEnabled(integration, true); err != nil {
			t.Fatal(err)
		}
		if err := store.SetGrant(client.ID, integration, true); err != nil {
			t.Fatal(err)
		}
		if integration.SupportsAccessLevels() {
			if err := store.SetAccess(client.ID, integration, identity.AccessFull); err != nil {
				t.Fatal(err)
			}
		}
	}
	for _, lowContext := range []bool{false, true} {
		if err := store.SetClientPreferences(client.ID, identity.InteractiveUIOff, lowContext); err != nil {
			t.Fatal(err)
		}
		catalogOAuth(t, server, key)
	}
}

func catalogOAuth(t *testing.T, server *Server, key string) []any {
	t.Helper()
	req := httptest.NewRequest(http.MethodPost, "http://localhost/mcp", strings.NewReader(`{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{}}`))
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "application/json, text/event-stream")
	req.Header.Set("Authorization", "Bearer "+key)
	req.Header.Set("MCP-Protocol-Version", "2025-06-18")
	w := httptest.NewRecorder()
	server.HTTPHandler(HTTPOptions{Auth: StoreAuth{server.Store.(*identity.Store)}, Via: "remote"}).ServeHTTP(w, req)
	var response map[string]any
	if err := json.Unmarshal(w.Body.Bytes(), &response); err != nil {
		t.Fatal(err)
	}
	result, _ := response["result"].(map[string]any)
	list, _ := result["tools"].([]any)
	if w.Code != http.StatusOK || len(list) == 0 || response["error"] != nil {
		t.Fatalf("catalog status=%d count=%d error=%v", w.Code, len(list), response["error"])
	}
	for _, item := range list {
		tool := item.(map[string]any)
		meta, _ := tool["_meta"].(map[string]any)
		schemes, _ := meta["securitySchemes"].([]any)
		if len(schemes) != 1 {
			t.Fatalf("%v missing OAuth metadata", tool["name"])
		}
		scheme := schemes[0].(map[string]any)
		scopes, _ := scheme["scopes"].([]any)
		if scheme["type"] != "oauth2" || len(scopes) != 1 || scopes[0] != ScopeMCP {
			t.Fatalf("%v has invalid OAuth metadata", tool["name"])
		}
	}
	return list
}
