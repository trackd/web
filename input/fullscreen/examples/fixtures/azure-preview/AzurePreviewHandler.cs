using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;

// Local responses for the real Azure DevOps manager UI. No requests leave this handler.
public sealed class AzurePreviewHandler : HttpMessageHandler
{
    private static readonly object[] Items =
    {
        WorkItem(184, "Ship the release dashboard", "Doing", "Active", "Mira Chen",
            "Show in-progress and completed deployments. Link each deployment to its validation run."),
        WorkItem(183, "Cache deployment packages", "Ready", "New", "Sam Ortiz",
            "Reuse signed artifacts between build and staging. Invalidate the cache when dependencies change."),
        WorkItem(182, "Add a rollback checklist", "Done", "Closed", "Nadia Shah",
            "Verify recovery against the previous release before enabling production promotion."),
        WorkItem(181, "Document the canary signals", "Doing", "Active", "Sam Ortiz",
            "Track error rate and p95 latency during the initial rollout.")
    };

    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken token)
    {
        token.ThrowIfCancellationRequested();
        string path = request.RequestUri.AbsolutePath.ToLowerInvariant();
        object response = new { value = Array.Empty<object>() };

        if (path.EndsWith("/boards"))
            response = new { value = new[] { new { id = "release-board", name = "Release stories" } } };
        else if (path.EndsWith("/boards/release-board"))
            response = new
            {
                columns = new[] { Lane("Ready", "New"), Lane("Doing", "Active"), Lane("Done", "Closed") },
                fields = new { columnField = new { referenceName = "WEF_release.Column" } }
            };
        else if (path.EndsWith("/teamsettings"))
            response = new { bugsBehavior = "asTasks" };
        else if (path.EndsWith("/workitemtypes"))
            response = new { value = new[] { new { name = "User Story" }, new { name = "Task" } } };
        else if (path.EndsWith("/workitemtypecategories/microsoft.bugcategory"))
            response = new { workItemTypes = new[] { new { name = "Bug" } } };
        else if (path.EndsWith("/teamfieldvalues"))
            response = new { defaultValue = "Atlas", values = new[] { new { value = "Atlas", includeChildren = true } } };
        else if (path.EndsWith("/wiql"))
            response = new { asOf = "2026-10-24T11:00:00Z", workItems = new[] { 184, 183, 182, 181 }.Select(id => new { id }) };
        else if (path.EndsWith("/workitemsbatch"))
            response = new { value = Items };
        else if (path.EndsWith("/comments"))
            response = new { comments = new[] { new { text = "Staging rollout verified.", createdBy = new { displayName = "Nadia Shah" } } } };
        else if (path.Contains("/wit/workitems/") && int.TryParse(path.Split('/').Last(), out int id) && id >= 181 && id <= 184)
            response = Items[184 - id];
        else if (path.EndsWith("/build/builds"))
            response = new
            {
                value = new[]
                {
                    Run(412, "Release validation", "failed", "10"),
                    Run(411, "Release validation", "succeeded", "09"),
                    Run(410, "Staging deployment", "succeeded", "08")
                }
            };
        else if (path.Contains("/build/builds/") && int.TryParse(path.Split('/').Last(), out int build))
            response = Run(build, build == 410 ? "Staging deployment" : "Release validation",
                build == 412 ? "failed" : "succeeded", "10");

        return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK)
        {
            Content = new StringContent(JsonSerializer.Serialize(response), Encoding.UTF8, "application/json")
        });
    }

    private static object Lane(string name, string state) =>
        new { name, stateMappings = new Dictionary<string, string> { ["User Story"] = state } };

    private static object WorkItem(int id, string title, string lane, string state, string owner, string description) =>
        new
        {
            id,
            rev = 1,
            fields = new Dictionary<string, object>
            {
                ["System.Title"] = title,
                ["System.WorkItemType"] = "User Story",
                ["System.State"] = state,
                ["System.AssignedTo"] = new { displayName = owner },
                ["System.Description"] = description,
                ["System.AreaPath"] = "Atlas",
                ["System.IterationPath"] = "Atlas\\Release 4",
                ["WEF_release.Column"] = lane
            }
        };

    private static object Run(int id, string name, string result, string hour) =>
        new
        {
            id,
            buildNumber = $"20261024.{id}",
            definition = new { name },
            sourceBranch = "refs/heads/main",
            status = "completed",
            result,
            startTime = $"2026-10-24T{hour}:00:00Z",
            finishTime = $"2026-10-24T{hour}:02:00Z"
        };
}
