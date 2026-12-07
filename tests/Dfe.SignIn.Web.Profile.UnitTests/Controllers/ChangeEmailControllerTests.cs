using System.Net;
using System.Security.Claims;
using Dfe.SignIn.Core.Contracts.Features.Users;
using Dfe.SignIn.Core.Contracts.Features.Users.ChangeEmailAddress;
using Dfe.SignIn.Core.Contracts.Features.Users.CheckIsBlockedEmail;
using Dfe.SignIn.Gateways.DistributedCache.Interactions;
using Dfe.SignIn.TestHelpers.Helpers;
using Dfe.SignIn.Web.Profile.Configuration;
using Dfe.SignIn.Web.Profile.Controllers;
using Dfe.SignIn.Web.Profile.Models;
using Dfe.SignIn.WebFramework.Mvc;
using Dfe.SignIn.WebFramework.Mvc.Configuration;
using Dfe.SignIn.WebFramework.Mvc.Features;
using Dfe.SignIn.WebFramework.Mvc.Models;
using FluentValidation;
using GovUk.Frontend.AspNetCore;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Routing;
using Microsoft.AspNetCore.Mvc.ViewFeatures;
using Microsoft.Extensions.Options;
using Moq;
using Moq.AutoMock;
using ProblemDetails = Microsoft.AspNetCore.Mvc.ProblemDetails;

namespace Dfe.SignIn.Web.Profile.UnitTests.Controllers;

[TestClass]
public sealed class ChangeEmailControllerTests
{
    private static ChangeEmailController CreateController(AutoMocker autoMocker, HttpContext httpContext,
        bool isEmailValidationEnabled = false)
    {
        autoMocker.GetMock<IOptionsMonitor<ApplicationOidcOptions>>()
            .Setup(x => x.CurrentValue)
            .Returns(new ApplicationOidcOptions {
                ClientId = "test",
            });

        autoMocker.GetMock<IOptionsMonitor<DistributedCacheInteractionLimiterOptions>>()
            .Setup(x => x.Get(nameof(InitiateChangeEmailAddressRequest)))
            .Returns(new DistributedCacheInteractionLimiterOptions {
                InteractionsPerTimePeriod = 4,
                TimePeriodInSeconds = 10,
            });

        autoMocker.Use(Options.Create(new EmailValidationSettings {
            Enabled = isEmailValidationEnabled,
        }));

        autoMocker.GetMock<IUsersApiClient>()
            .SetReturnsDefault(Task.FromResult(RefitTestHelper.CreateSuccessResponse()));

        var controller = autoMocker.CreateInstance<ChangeEmailController>();

        controller.ControllerContext = new ControllerContext { HttpContext = httpContext };
        controller.TempData = autoMocker.CreateInstance<TempDataDictionary>();

        var mockUrlHelper = new Mock<IUrlHelper>();
        mockUrlHelper
            .Setup(x => x.Action(It.IsAny<UrlActionContext>()))
            .Returns<UrlActionContext>(context => $"/{context.Controller}/{context.Action}");
        controller.Url = mockUrlHelper.Object;

        return controller;
    }

    private static ChangeEmailController CreateControllerAuthenticated(AutoMocker autoMocker,
        bool isEmailBlacklistBehaviourEnabled = false)
    {
        autoMocker.Use<IValidator<ChangeEmailViewModel>>(new ChangeEmailViewModelValidator());
        autoMocker.Use<IValidator<VerificationCodeViewModel>>(new VerificationCodeViewModelValidator());

        var httpContext = new DefaultHttpContext();
        httpContext.Features.Set<IUserProfileFeature>(new UserProfileFeature {
            UserId = new Guid("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"),
            IsEntra = false,
            IsInternalUser = false,
            FirstName = "Alex",
            LastName = "Johnson",
            EmailAddress = "alex.johnson@example.com",
            JobTitle = "Software Developer",
        });

        httpContext.User = new ClaimsPrincipal(new ClaimsIdentity([
            new(ClaimTypes.NameIdentifier, "15eb0a65-2d08-4f96-8dc9-9d77798e6c54"),
        ], "TestAuth"));

        return CreateController(autoMocker, httpContext, isEmailBlacklistBehaviourEnabled);
    }

    private static ChangeEmailController CreateControllerAnonymous(AutoMocker autoMocker, bool isEmailBlacklistBehaviourEnabled = false)
    {
        return CreateController(autoMocker, new DefaultHttpContext(), isEmailBlacklistBehaviourEnabled);
    }

    private static void SetupFakePendingEmailChange(AutoMocker autoMocker)
    {
        autoMocker.GetMock<IUsersApiClient>()
            .Setup(x => x.GetPendingChangeEmail(
                It.IsAny<Guid>(),
                It.IsAny<CancellationToken>()))
            .ReturnsAsync(RefitTestHelper.CreateSuccessResponse(new GetPendingChangeEmailResponse {
                NewEmailAddress = "alex.new@example.com",
                CreatedAtUtc = new DateTime(2025, 11, 15, 11, 43, 11, DateTimeKind.Utc),
                ExpiryTimeUtc = new DateTime(2025, 11, 15, 12, 43, 11, DateTimeKind.Utc),
                HasExpired = false,
            }));
    }

    [TestMethod]
    [DataRow(HttpStatusCode.InternalServerError)]
    [DataRow(HttpStatusCode.OK)]
    public async Task PostIndex_ShowsSystemError_WhenBlocklistCheckFails(HttpStatusCode statusCode)
    {
        var autoMocker = new AutoMocker();
        var controller = CreateControllerAuthenticated(autoMocker, isEmailBlacklistBehaviourEnabled: true);
        autoMocker.GetMock<IUsersApiClient>()
            .Setup(x => x.CheckIfEmailAddressIsBlocked(It.IsAny<CheckIsBlockedEmailAddressRequest>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(statusCode == HttpStatusCode.OK
                ? RefitTestHelper.CreateSuccessResponse<CheckIsBlockedEmailAddressResponse>(null!)
                : RefitTestHelper.CreateProblemResponse<CheckIsBlockedEmailAddressResponse>(statusCode));

        var result = await controller.PostIndex(null,
            new ChangeEmailViewModel { EmailAddressInput = "new@example.com" }, CancellationToken.None);

        Assert.AreEqual("System error", TypeAssert.IsViewModelType<ErrorViewModel>(result).Heading);
        Assert.IsTrue(controller.ModelState.IsValid);
        autoMocker.GetMock<IUsersApiClient>()
            .Verify(x => x.InitiateChangeEmailAddress(It.IsAny<Guid>(), It.IsAny<InitiateChangeEmailAddressRequest>(),
                It.IsAny<CancellationToken>()), Times.Never);
    }

    [TestMethod]
    [DataRow(false, HttpStatusCode.InternalServerError)]
    [DataRow(true, HttpStatusCode.InternalServerError)]
    [DataRow(true, HttpStatusCode.OK)]
    public async Task VerificationCode_ShowsSystemError_WhenPendingLookupFails(bool anonymous, HttpStatusCode statusCode)
    {
        var autoMocker = new AutoMocker();
        var controller = anonymous ? CreateControllerAnonymous(autoMocker) : CreateControllerAuthenticated(autoMocker);
        autoMocker.GetMock<IUsersApiClient>()
            .Setup(x => x.GetPendingChangeEmail(It.IsAny<Guid>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(statusCode == HttpStatusCode.OK
                ? RefitTestHelper.CreateSuccessResponse<GetPendingChangeEmailResponse>(null!)
                : RefitTestHelper.CreateProblemResponse<GetPendingChangeEmailResponse>(statusCode));

        var result = anonymous
            ? await controller.VerificationCodeAnonymous(Guid.NewGuid(), CancellationToken.None)
            : await controller.VerificationCode(CancellationToken.None);

        Assert.AreEqual("System error", TypeAssert.IsViewModelType<ErrorViewModel>(result).Heading);
        Assert.IsTrue(controller.ModelState.IsValid);
    }

    [TestMethod]
    [DataRow("initiate", false)]
    [DataRow("blocklist", false)]
    [DataRow("confirm", false)]
    [DataRow("pending", false)]
    [DataRow("cancel", false)]
    [DataRow("initiate", true)]
    [DataRow("blocklist", true)]
    [DataRow("confirm", true)]
    [DataRow("pending", true)]
    [DataRow("cancel", true)]
    public async Task ApiCall_HandlesExceptionsWithoutSwallowingCancellation(string operation, bool cancelled)
    {
        var autoMocker = new AutoMocker();
        var controller = CreateControllerAuthenticated(autoMocker, isEmailBlacklistBehaviourEnabled: operation == "blocklist");
        using var cancellation = new CancellationTokenSource();
        if (cancelled) {
            cancellation.Cancel();
        }
        Exception exception = cancelled
            ? new OperationCanceledException(cancellation.Token)
            : new HttpRequestException("API unavailable");
        var client = autoMocker.GetMock<IUsersApiClient>();
        switch (operation) {
            case "initiate":
                client.Setup(x => x.InitiateChangeEmailAddress(It.IsAny<Guid>(), It.IsAny<InitiateChangeEmailAddressRequest>(), cancellation.Token))
                    .ThrowsAsync(exception);
                break;
            case "blocklist":
                client.Setup(x => x.CheckIfEmailAddressIsBlocked(It.IsAny<CheckIsBlockedEmailAddressRequest>(), cancellation.Token))
                    .ThrowsAsync(exception);
                break;
            case "confirm":
                client.Setup(x => x.ConfirmChangeEmailAddress(It.IsAny<Guid>(), It.IsAny<ConfirmChangeEmailAddressRequest>(), cancellation.Token))
                    .ThrowsAsync(exception);
                break;
            case "pending":
                client.Setup(x => x.GetPendingChangeEmail(It.IsAny<Guid>(), cancellation.Token)).ThrowsAsync(exception);
                break;
            case "cancel":
                client.Setup(x => x.CancelChangeEmailAddress(It.IsAny<Guid>(), cancellation.Token)).ThrowsAsync(exception);
                break;
            default:
                throw new ArgumentOutOfRangeException(nameof(operation));
        }

        Task<IActionResult> Invoke()
        {
            return operation switch {
                "initiate" or "blocklist" => controller.PostIndex(null,
                    new ChangeEmailViewModel { EmailAddressInput = "new@example.com" }, cancellation.Token),
                "confirm" => controller.PostVerificationCode(new VerificationCodeViewModel {
                    UserId = controller.User.GetUserId(),
                    NewEmailAddress = "new@example.com",
                    VerificationCodeInput = "123456",
                }, cancellation.Token),
                "pending" => controller.VerificationCode(cancellation.Token),
                "cancel" => controller.PostCancel(cancellation.Token),
                _ => throw new ArgumentOutOfRangeException(nameof(operation)),
            };
        }

        if (cancelled) {
            await Assert.ThrowsAsync<OperationCanceledException>(Invoke);
        }
        else {
            Assert.AreEqual("System error", TypeAssert.IsViewModelType<ErrorViewModel>(await Invoke()).Heading);
        }
    }

    private static void SetupNoPendingEmailChange(AutoMocker autoMocker)
    {
        autoMocker.GetMock<IUsersApiClient>()
            .Setup(x => x.GetPendingChangeEmail(
                It.IsAny<Guid>(),
                It.IsAny<CancellationToken>()))
            .ReturnsAsync(RefitTestHelper.CreateProblemResponse<GetPendingChangeEmailResponse>(HttpStatusCode.NotFound));
    }

    private static void SetupNoPendingChangeConfirmation(AutoMocker autoMocker)
    {
        autoMocker.GetMock<IUsersApiClient>()
            .Setup(x => x.ConfirmChangeEmailAddress(
                It.IsAny<Guid>(),
                It.IsAny<ConfirmChangeEmailAddressRequest>(),
                It.IsAny<CancellationToken>()))
            .ReturnsAsync(RefitTestHelper.CreateProblemResponse<ConfirmChangeEmailAddressResponse>(
                HttpStatusCode.BadRequest,
                new ProblemDetails {
                    Type = ChangeEmailErrors.NoPendingRequest.Code,
                    Detail = "No pending change email request found"
                }));
    }

    #region Index()

    [TestMethod]
    public void Index_PresentsExpectedView()
    {
        var controller = CreateControllerAuthenticated(new AutoMocker());

        var result = controller.Index();

        var viewResult = TypeAssert.IsType<ViewResult>(result);
        Assert.AreEqual("Index", viewResult.ViewName);
    }

    #endregion

    #region PostIndex(bool?, ChangeEmailViewModel)

    [TestMethod]
    [DataRow("", "Email address is required.", DisplayName = "Empty email")]
    [DataRow("invalid-email", "Invalid email format.", DisplayName = "Malformed email")]
    [DataRow("aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa@bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb.cccccccccccccccccccccccccccccccccccccccccccccccccc.dddddddddddddddddddddddddddddddddddddddddddddddddd.com", "Email exceeds max length.",
        DisplayName = "Over max length email")]
    public async Task PostIndex_ReturnsFormView_WhenModelStateIsInvalid(string emailAddress, string expectedErrorMessage)
    {
        var controller = CreateControllerAuthenticated(new AutoMocker());

        controller.ModelState.AddModelError("", expectedErrorMessage);

        var result = await controller.PostIndex(resend: false, viewModel: new() {
            EmailAddressInput = emailAddress,
        }, cancellationToken: CancellationToken.None);

        var viewResult = TypeAssert.IsType<ViewResult>(result);
        Assert.AreEqual("Index", viewResult.ViewName);
    }

    [TestMethod]
    public async Task PostIndex_SendsExpectedInitiateChangeEmailAddressRequest()
    {
        var autoMocker = new AutoMocker();

        InitiateChangeEmailAddressRequest? capturedRequest = null;
        autoMocker.GetMock<IUsersApiClient>()
            .Setup(x => x.InitiateChangeEmailAddress(
                It.IsAny<Guid>(),
                It.IsAny<InitiateChangeEmailAddressRequest>(),
                It.IsAny<CancellationToken>()))
            .Callback<Guid, InitiateChangeEmailAddressRequest, CancellationToken>(
                (userId, req, ct) => capturedRequest = req)
            .ReturnsAsync(RefitTestHelper.CreateSuccessResponse());

        var controller = CreateControllerAuthenticated(autoMocker);

        await controller.PostIndex(resend: true, viewModel: new() {
            EmailAddressInput = "alex.new@example.com",
        }, cancellationToken: CancellationToken.None);

        Assert.IsNotNull(capturedRequest);
        Assert.AreEqual("test", capturedRequest.ClientId);
        Assert.IsTrue(capturedRequest.IsSelfInvoked);
    }

    [TestMethod]
    public async Task PostIndex_SetsFlashNotification_WhenResendQueryParameterIsTrue()
    {
        var controller = CreateControllerAuthenticated(new AutoMocker());

        await controller.PostIndex(resend: true, viewModel: new() {
            EmailAddressInput = "alex.new@example.com",
        }, cancellationToken: CancellationToken.None);

        var flashNotification = controller.TempData.GetFlashNotification();
        Assert.IsNotNull(flashNotification);
        Assert.AreEqual("Verification code resent", flashNotification.Heading);
        Assert.Contains("We have sent an account verification email to alex.new@example.com.", flashNotification.Message);
    }

    [TestMethod]
    public async Task PostIndex_DoesNotSetFlashNotification_WhenResendQueryParameterIsFalse()
    {
        var controller = CreateControllerAuthenticated(new AutoMocker());

        await controller.PostIndex(resend: false, viewModel: new() {
            EmailAddressInput = "alex.new@example.com",
        }, cancellationToken: CancellationToken.None);

        var flashNotification = controller.TempData.GetFlashNotification();
        Assert.IsNull(flashNotification);
    }

    [TestMethod]
    public async Task PostIndex_DoesNotHideResend()
    {
        var controller = CreateControllerAuthenticated(new AutoMocker(), false);

        await controller.PostIndex(resend: false, viewModel: new() {
            EmailAddressInput = "alex.new@example.com",
        }, cancellationToken: CancellationToken.None);

        bool hideResend = (bool)controller.TempData[VerificationCodeViewModel.HideResendVerificationTempDataKey]!;
        Assert.IsFalse(hideResend);
    }

    [TestMethod]
    public async Task PostIndex_SetsFlashNotification_WhenInteractionRejectedByLimiter_AndPendingEmailChange()
    {
        var autoMocker = new AutoMocker();

        autoMocker.GetMock<IUsersApiClient>()
            .Setup(x => x.InitiateChangeEmailAddress(It.IsAny<Guid>(), It.IsAny<InitiateChangeEmailAddressRequest>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(RefitTestHelper.CreateProblemResponse(
                HttpStatusCode.TooManyRequests,
                new ProblemDetails {
                    Detail = "For security, only 4 verification code requests can be sent. Wait 10 seconds before raising another request, or enter your verification code below."
                }));

        SetupFakePendingEmailChange(autoMocker);

        var controller = CreateControllerAuthenticated(autoMocker);

        await controller.PostIndex(resend: true, viewModel: new() {
            EmailAddressInput = "alex.new@example.com",
        }, cancellationToken: CancellationToken.None);

        var flashNotification = controller.TempData.GetFlashNotification();
        Assert.IsNotNull(flashNotification);
        Assert.AreEqual("Verification code limit reached", flashNotification.Heading);
        Assert.Contains("For security, only 4 verification code requests can be sent.", flashNotification.Message);
        Assert.Contains("Wait 10 seconds before raising another request, or enter your verification code below.", flashNotification.Message);

        bool hideResend = (bool)controller.TempData[VerificationCodeViewModel.HideResendVerificationTempDataKey]!;
        Assert.IsTrue(hideResend);
    }

    [TestMethod]
    public async Task PostIndex_SetsFlashNotification_WhenInteractionRejectedByLimiter_AndNoPendingEmailChange()
    {
        var autoMocker = new AutoMocker();

        autoMocker.GetMock<IUsersApiClient>()
            .Setup(x => x.InitiateChangeEmailAddress(It.IsAny<Guid>(), It.IsAny<InitiateChangeEmailAddressRequest>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(RefitTestHelper.CreateProblemResponse(
                HttpStatusCode.TooManyRequests,
                new ProblemDetails {
                    Detail = "For security, only 4 verification code requests can be sent. Wait 10 seconds before trying again."
                }));

        var controller = CreateControllerAuthenticated(autoMocker);

        await controller.PostIndex(resend: true, viewModel: new() {
            EmailAddressInput = "alex.new@example.com",
        }, cancellationToken: CancellationToken.None);

        var flashNotification = controller.TempData.GetFlashNotification();
        Assert.IsNotNull(flashNotification);
        Assert.AreEqual("Verification code limit reached", flashNotification.Heading);
        Assert.Contains("For security, only 4 verification code requests can be sent.", flashNotification.Message);
        Assert.Contains("Wait 10 seconds before trying again.", flashNotification.Message);

        bool hideResend = (bool)controller.TempData[VerificationCodeViewModel.HideResendVerificationTempDataKey]!;
        Assert.IsTrue(hideResend);
    }

    [TestMethod]
    public async Task PostIndex_PresentsFormWithModelError_WhenApiReturnsBadRequest()
    {
        var autoMocker = new AutoMocker();

        autoMocker.GetMock<IUsersApiClient>()
            .Setup(x => x.InitiateChangeEmailAddress(
                It.IsAny<Guid>(),
                It.IsAny<InitiateChangeEmailAddressRequest>(),
                It.IsAny<CancellationToken>()))
            .ReturnsAsync(RefitTestHelper.CreateProblemResponse(
                HttpStatusCode.BadRequest,
                new ProblemDetails {
                    Detail = "The email address is already in use by another"
                }));

        var controller = CreateControllerAuthenticated(autoMocker);

        var result = await controller.PostIndex(resend: false, viewModel: new() {
            EmailAddressInput = "alex.new@example.com",
        }, cancellationToken: CancellationToken.None);

        var viewResult = TypeAssert.IsType<RedirectToActionResult>(result);
        Assert.AreEqual("VerificationCode", viewResult.ActionName);
    }

    [TestMethod]
    public async Task PostIndex_PresentsErrorView_WhenApiReturnsInternalServerError()
    {
        var autoMocker = new AutoMocker();

        autoMocker.GetMock<IUsersApiClient>()
            .Setup(x => x.InitiateChangeEmailAddress(
                It.IsAny<Guid>(),
                It.IsAny<InitiateChangeEmailAddressRequest>(),
                It.IsAny<CancellationToken>()))
            .ReturnsAsync(RefitTestHelper.CreateProblemResponse(HttpStatusCode.InternalServerError));

        var controller = CreateControllerAuthenticated(autoMocker);

        var result = await controller.PostIndex(resend: false, viewModel: new() {
            EmailAddressInput = "alex.new@example.com",
        }, cancellationToken: CancellationToken.None);

        AssertPresentsEmailUpdateFailedErrorView(result);
    }

    [TestMethod]
    public async Task PostIndex_RedirectsToVerificationCodeForm()
    {
        var controller = CreateControllerAuthenticated(new AutoMocker());

        var result = await controller.PostIndex(resend: true, viewModel: new() {
            EmailAddressInput = "alex.new@example.com",
        }, cancellationToken: CancellationToken.None);

        var redirectResult = TypeAssert.IsType<RedirectToActionResult>(result);
        Assert.AreEqual(nameof(ChangeEmailController.VerificationCode), redirectResult.ActionName);
    }

    [TestMethod]
    public async Task PostIndex_ShowsModelErrorWhenEmailIsOnBlacklistAndEmailValidationEnabled()
    {
        var autoMock = new AutoMocker();
        var usersApiClient = new Mock<IUsersApiClient>();

        usersApiClient
            .Setup(x => x.CheckIfEmailAddressIsBlocked(
                It.IsAny<CheckIsBlockedEmailAddressRequest>(),
                It.IsAny<CancellationToken>()))
            .ReturnsAsync(RefitTestHelper.CreateSuccessResponse(
                new CheckIsBlockedEmailAddressResponse { IsBlocked = true }));

        autoMock.Use(usersApiClient);

        var controller = CreateControllerAuthenticated(autoMock, true);

        var result = await controller.PostIndex(resend: true, viewModel: new() {
            EmailAddressInput = "alex.new@example.com",
        }, cancellationToken: CancellationToken.None);

        var viewResult = TypeAssert.IsType<ViewResult>(result);
        Assert.AreEqual("Index", viewResult.ViewName);
        Assert.IsFalse(controller.ModelState.IsValid);

        var error = controller.ModelState[nameof(ChangeEmailViewModel.EmailAddressInput)]?.Errors.Single();

        Assert.IsNotNull(error);
        Assert.AreEqual("This email address is not valid for this service. Generic email names (for example, headmaster@, admin@) and domains (for example, @yahoo.co.uk, @gmail.com) compromise security. Enter an email address that is associated with your organisation.", error.ErrorMessage);
    }

    [TestMethod]
    public async Task PostIndex_ReturnsSuccessWhenEmailIsOnBlacklistAndEmailValidationDisabled()
    {
        var autoMock = new AutoMocker();
        var usersApiClient = new Mock<IUsersApiClient>();

        usersApiClient.Setup(x => x.CheckIfEmailAddressIsBlocked(
            It.IsAny<CheckIsBlockedEmailAddressRequest>(),
            It.IsAny<CancellationToken>()))
            .ReturnsAsync(RefitTestHelper.CreateSuccessResponse(
                new CheckIsBlockedEmailAddressResponse { IsBlocked = true }));

        autoMock.Use(usersApiClient);

        var controller = CreateControllerAuthenticated(autoMock, false);

        var result = await controller.PostIndex(resend: true, viewModel: new() {
            EmailAddressInput = "alex.new@example.com",
        }, cancellationToken: CancellationToken.None);

        var redirectResult = TypeAssert.IsType<RedirectToActionResult>(result);
        Assert.AreEqual(nameof(ChangeEmailController.VerificationCode), redirectResult.ActionName);

    }

    [TestMethod]
    public async Task PostIndex_ReturnsSucessWhenEmailIsNotOnBlacklistAndEmailValidationEnabled()
    {
        var autoMock = new AutoMocker();
        var usersApiClient = new Mock<IUsersApiClient>();

        usersApiClient.Setup(x => x.CheckIfEmailAddressIsBlocked(
            It.IsAny<CheckIsBlockedEmailAddressRequest>(),
            It.IsAny<CancellationToken>()))
            .ReturnsAsync(RefitTestHelper.CreateSuccessResponse(
                new CheckIsBlockedEmailAddressResponse { IsBlocked = false }));

        autoMock.Use(usersApiClient);

        var controller = CreateControllerAuthenticated(autoMock, true);

        var result = await controller.PostIndex(resend: true, viewModel: new() {
            EmailAddressInput = "alex.new@example.com",
        }, cancellationToken: CancellationToken.None);

        var redirectResult = TypeAssert.IsType<RedirectToActionResult>(result);
        Assert.AreEqual(nameof(ChangeEmailController.VerificationCode), redirectResult.ActionName);

    }

    #endregion

    #region VerificationCode(CancellationToken)

    [TestMethod]
    public async Task VerificationCode_RedirectsHomeWhenNoPendingChange()
    {
        var autoMocker = new AutoMocker();
        SetupNoPendingEmailChange(autoMocker);

        var controller = CreateControllerAuthenticated(autoMocker);

        var result = await controller.VerificationCode(CancellationToken.None);

        var vResult = TypeAssert.IsType<ViewResult>(result);
        Assert.AreEqual(nameof(ChangeEmailController.VerificationCode), vResult.ViewName);
    }

    [TestMethod]
    public async Task VerificationCode_ClearsAnyPreviousInputs()
    {
        var autoMocker = new AutoMocker();
        SetupFakePendingEmailChange(autoMocker);
        var controller = CreateControllerAuthenticated(autoMocker);

        controller.ModelState.SetModelValue(nameof(VerificationCodeViewModel.VerificationCodeInput), "abc123", "abc123");
        controller.ModelState.MarkFieldValid(nameof(VerificationCodeViewModel.VerificationCodeInput));

        await controller.VerificationCode(CancellationToken.None);

        var currentInputState = controller.ModelState[nameof(VerificationCodeViewModel.VerificationCodeInput)];
        Assert.IsNull(currentInputState!.RawValue);
        Assert.AreEqual("", currentInputState.AttemptedValue);
    }

    [TestMethod]
    public async Task VerificationCode_PresentsExpectedView()
    {
        var autoMocker = new AutoMocker();
        SetupFakePendingEmailChange(autoMocker);
        var controller = CreateControllerAuthenticated(autoMocker);

        var result = await controller.VerificationCode(CancellationToken.None);

        var viewResult = TypeAssert.IsType<ViewResult>(result);
        Assert.AreEqual("VerificationCode", viewResult.ViewName);

        var viewModel = TypeAssert.IsType<VerificationCodeViewModel>(viewResult.Model);
        Assert.AreEqual(new Guid("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"), viewModel.UserId);
        Assert.AreEqual("alex.new@example.com", viewModel.NewEmailAddress);
    }

    #endregion

    #region VerificationCodeAnonymous(Guid, CancellationToken)

    [TestMethod]
    public async Task VerificationCodeAnonymous_RedirectsHome_WhenNoPendingChange()
    {
        var autoMocker = new AutoMocker();
        SetupNoPendingEmailChange(autoMocker);

        var controller = CreateControllerAnonymous(autoMocker);

        var result = await controller.VerificationCodeAnonymous(
            new Guid("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"),
            CancellationToken.None);

        var vResult = TypeAssert.IsType<ViewResult>(result);
        Assert.AreEqual(nameof(ChangeEmailController.VerificationCode), vResult.ViewName);
    }

    [TestMethod]
    public async Task VerificationCodeAnonymous_ClearsAnyPreviousInputs()
    {
        var autoMocker = new AutoMocker();
        SetupFakePendingEmailChange(autoMocker);
        var controller = CreateControllerAnonymous(autoMocker);

        controller.ModelState.SetModelValue(nameof(VerificationCodeViewModel.VerificationCodeInput), "abc123", "abc123");
        controller.ModelState.MarkFieldValid(nameof(VerificationCodeViewModel.VerificationCodeInput));

        await controller.VerificationCodeAnonymous(
            new Guid("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"),
            CancellationToken.None);

        var currentInputState = controller.ModelState[nameof(VerificationCodeViewModel.VerificationCodeInput)];
        Assert.IsNull(currentInputState!.RawValue);
        Assert.AreEqual("", currentInputState.AttemptedValue);
    }

    [TestMethod]
    public async Task VerificationCodeAnonymous_PresentsExpectedView()
    {
        var autoMocker = new AutoMocker();
        SetupFakePendingEmailChange(autoMocker);
        var controller = CreateControllerAnonymous(autoMocker);

        var result = await controller.VerificationCodeAnonymous(
            new Guid("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"),
            CancellationToken.None);

        var viewResult = TypeAssert.IsType<ViewResult>(result);
        Assert.AreEqual("VerificationCode", viewResult.ViewName);

        var viewModel = TypeAssert.IsType<VerificationCodeViewModel>(viewResult.Model);
        Assert.AreEqual(new Guid("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"), viewModel.UserId);
        Assert.AreEqual("alex.new@example.com", viewModel.NewEmailAddress);
    }

    #endregion

    #region PostAnonymousVerificationCode(Guid, VerificationCodeViewModel, CancellationToken)

    [TestMethod]
    public async Task PostVerificationCode_UsesAuthenticatedUserId()
    {
        var autoMocker = new AutoMocker();
        autoMocker.GetMock<IUsersApiClient>()
            .Setup(x => x.ConfirmChangeEmailAddress(
                It.IsAny<Guid>(),
                It.IsAny<ConfirmChangeEmailAddressRequest>(),
                It.IsAny<CancellationToken>()))
            .ReturnsAsync(RefitTestHelper.CreateSuccessResponse(new ConfirmChangeEmailAddressResponse {
                NewEmailAddress = "alex.new@example.com",
            }));

        var controller = CreateControllerAuthenticated(autoMocker);

        var result = await controller.PostVerificationCode(
            new VerificationCodeViewModel {
                UserId = Guid.NewGuid(),
                NewEmailAddress = "alex.new@example.com",
                VerificationCodeInput = "ABC1234"
            },
            CancellationToken.None);

        var redirectResult = TypeAssert.IsType<RedirectToActionResult>(result);
        Assert.AreEqual(nameof(ChangeEmailController.Complete), redirectResult.ActionName);
        autoMocker.GetMock<IUsersApiClient>()
            .Verify(x => x.ConfirmChangeEmailAddress(
                new Guid("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"),
                It.IsAny<ConfirmChangeEmailAddressRequest>(),
                It.IsAny<CancellationToken>()), Times.Once);
    }

    [TestMethod]
    public async Task PostVerificationCode_LeavesUserOnVerifyPage_WhenNoPendingChange()
    {
        var autoMocker = new AutoMocker();
        SetupNoPendingChangeConfirmation(autoMocker);
        SetupNoPendingEmailChange(autoMocker);

        var controller = CreateControllerAuthenticated(autoMocker);

        var result = await controller.PostAnonymousVerificationCode(
            new Guid("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"),
            new VerificationCodeViewModel {
                UserId = new Guid("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"),
                NewEmailAddress = "alex.new@example.com",
                VerificationCodeInput = "ABC1234"
            },
            CancellationToken.None
        );

        var redirectResult = TypeAssert.IsType<ViewResult>(result);
        Assert.AreEqual("VerificationCode", redirectResult.ViewName);
        var errorMessages = controller.ModelState.Values
            .SelectMany(x => x.Errors)
            .Select(x => x.ErrorMessage)
            .ToArray();
        Assert.IsTrue(errorMessages.Contains("The verification code you entered is incorrect. Please check and try again."));
        Assert.IsFalse(errorMessages.Contains("No pending change email request found"));
    }

    [TestMethod]
    public async Task PostVerificationCode_FetchesPendingEmailOnce_WhenNoPendingChange()
    {
        var autoMocker = new AutoMocker();
        SetupNoPendingChangeConfirmation(autoMocker);
        SetupNoPendingEmailChange(autoMocker);
        var controller = CreateControllerAuthenticated(autoMocker);

        await controller.PostAnonymousVerificationCode(
            Guid.Parse("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"),
            new VerificationCodeViewModel {
                UserId = Guid.Parse("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"),
                NewEmailAddress = "alex.new@example.com",
                VerificationCodeInput = "ABC1234"
            },
            CancellationToken.None);

        autoMocker.GetMock<IUsersApiClient>()
            .Verify(x => x.GetPendingChangeEmail(It.IsAny<Guid>(), It.IsAny<CancellationToken>()), Times.Once);
    }

    [TestMethod]
    public async Task PostVerificationCode_PresentsFormToVerifyCode_WhenModelStateInvalid()
    {
        var autoMocker = new AutoMocker();
        SetupFakePendingEmailChange(autoMocker);
        var controller = CreateControllerAuthenticated(autoMocker);

        controller.ModelState.AddModelError("", "Fake input error.");

        var result = await controller.PostAnonymousVerificationCode(
            new Guid("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"),
            new VerificationCodeViewModel {
                UserId = new Guid("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"),
                NewEmailAddress = "alex.new@example.com",
            },
            CancellationToken.None
        );

        var viewResult = TypeAssert.IsType<ViewResult>(result);
        Assert.AreEqual("VerificationCode", viewResult.ViewName);

        var viewModel = TypeAssert.IsType<VerificationCodeViewModel>(viewResult.Model);
        Assert.AreEqual(new Guid("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"), viewModel.UserId);
        Assert.AreEqual("alex.new@example.com", viewModel.NewEmailAddress);
    }

    [TestMethod]
    public async Task PostVerificationCode_RedirectsToComplete_WhenSuccessful()
    {
        var autoMocker = new AutoMocker();
        SetupFakePendingEmailChange(autoMocker);

        autoMocker.GetMock<IUsersApiClient>()
            .Setup(x => x.ConfirmChangeEmailAddress(
                It.IsAny<Guid>(),
                It.IsAny<ConfirmChangeEmailAddressRequest>(),
                It.IsAny<CancellationToken>()))
            .ReturnsAsync(RefitTestHelper.CreateSuccessResponse(new ConfirmChangeEmailAddressResponse {
                NewEmailAddress = "alex.new@example.com",
            }));

        var controller = CreateControllerAuthenticated(autoMocker);

        var result = await controller.PostAnonymousVerificationCode(
            new Guid("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"),
            new VerificationCodeViewModel {
                UserId = new Guid("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"),
                NewEmailAddress = "alex.new@example.com",
                VerificationCodeInput = "ABC1234"
            },
            CancellationToken.None
        );

        var redirectResult = TypeAssert.IsType<RedirectToActionResult>(result);
        Assert.AreEqual(nameof(ChangeEmailController.Complete), redirectResult.ActionName);
    }

    [TestMethod]
    public async Task PostVerificationCode_PresentsError_WhenFailedToUpdateAuthenticationMethod()
    {
        var autoMocker = new AutoMocker();

        var successWithWarningResponse = RefitTestHelper.CreateSuccessResponse(new ConfirmChangeEmailAddressResponse {
            NewEmailAddress = "alex.new@example.com",
            Warnings = [ChangeEmailWarnings.EntraMfaSyncFailedWarning("FailedToUpdateAuthenticationMethodException")],
        });

        autoMocker.GetMock<IUsersApiClient>()
            .Setup(x => x.ConfirmChangeEmailAddress(
                It.IsAny<Guid>(),
                It.IsAny<ConfirmChangeEmailAddressRequest>(),
                It.IsAny<CancellationToken>()))
            .ReturnsAsync(successWithWarningResponse);

        var controller = CreateControllerAuthenticated(autoMocker);

        var result = await controller.PostAnonymousVerificationCode(
            new Guid("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"),
            new VerificationCodeViewModel {
                UserId = new Guid("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"),
                NewEmailAddress = "alex.new@example.com",
                VerificationCodeInput = "ABC1234"
            },
            CancellationToken.None
        );

        AssertPresentsEmailMfaSyncFailedErrorView(result);
    }

    [TestMethod]
    public async Task PostVerificationCode_PresentsError_WhenUnexpectedFailureOccurs()
    {
        var autoMocker = new AutoMocker();

        autoMocker.GetMock<IUsersApiClient>()
            .Setup(x => x.ConfirmChangeEmailAddress(
                It.IsAny<Guid>(),
                It.IsAny<ConfirmChangeEmailAddressRequest>(),
                It.IsAny<CancellationToken>()))
            .ReturnsAsync(RefitTestHelper.CreateProblemResponse<ConfirmChangeEmailAddressResponse>(HttpStatusCode.InternalServerError));

        var controller = CreateControllerAuthenticated(autoMocker);

        var result = await controller.PostAnonymousVerificationCode(
            new Guid("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"),
            new VerificationCodeViewModel {
                UserId = new Guid("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"),
                NewEmailAddress = "alex.new@example.com",
                VerificationCodeInput = "ABC1234"
            },
            CancellationToken.None
        );

        AssertPresentsEmailUpdateFailedErrorView(result);
    }

    [TestMethod]
    public async Task PostVerificationCode_PresentsFormWithModelError_WhenInvalidCodeEntered()
    {
        var autoMocker = new AutoMocker();
        SetupFakePendingEmailChange(autoMocker);

        var problemDetails = new ValidationProblemDetails {
            Errors = {
                [nameof(ConfirmChangeEmailAddressRequest.VerificationCode)] = ["The verification code you entered is incorrect"]
            }
        };

        autoMocker.GetMock<IUsersApiClient>()
            .Setup(x => x.ConfirmChangeEmailAddress(
                It.IsAny<Guid>(),
                It.IsAny<ConfirmChangeEmailAddressRequest>(),
                It.IsAny<CancellationToken>()))
            .ReturnsAsync(RefitTestHelper.CreateProblemResponse<ConfirmChangeEmailAddressResponse>(
                HttpStatusCode.BadRequest,
                problemDetails));

        var controller = CreateControllerAuthenticated(autoMocker);

        var result = await controller.PostAnonymousVerificationCode(
            new Guid("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"),
            new VerificationCodeViewModel {
                UserId = new Guid("15eb0a65-2d08-4f96-8dc9-9d77798e6c54"),
                NewEmailAddress = "alex.new@example.com",
                VerificationCodeInput = "WRONG"
            },
            CancellationToken.None
        );

        var viewResult = TypeAssert.IsType<ViewResult>(result);
        Assert.AreEqual("VerificationCode", viewResult.ViewName);
        Assert.IsFalse(controller.ModelState.IsValid);
        var error = controller.ModelState[nameof(VerificationCodeViewModel.VerificationCodeInput)]?.Errors.Single();
        Assert.IsNotNull(error);
        Assert.AreEqual("The verification code you entered is incorrect", error.ErrorMessage);
    }

    #endregion

    #region Complete()

    [TestMethod]
    public void Complete_PresentsExpectedView()
    {
        var controller = CreateControllerAuthenticated(new AutoMocker());

        var result = controller.Complete();

        var viewResult = TypeAssert.IsType<ViewResult>(result);
        Assert.AreEqual("Complete", viewResult.ViewName);
    }

    #endregion

    #region PostComplete()

    [TestMethod]
    public void PostComplete_FlashCancelled()
    {
        var controller = CreateControllerAuthenticated(new AutoMocker());

        controller.PostComplete();

        var flashNotification = controller.TempData.GetFlashNotification();
        Assert.IsNotNull(flashNotification);
        Assert.AreEqual(NotificationBannerType.Success, flashNotification.Type);
        Assert.AreEqual("Email address updated successfully", flashNotification.Heading);
        Assert.AreEqual("Please allow up to 10 minutes for the changes to take effect before signing back into your account.", flashNotification.Message);
    }

    [TestMethod]
    public void PostComplete_RedirectsToHome()
    {
        var controller = CreateControllerAuthenticated(new AutoMocker());

        var result = controller.PostComplete();

        var redirectResult = TypeAssert.IsType<RedirectToActionResult>(result);
        Assert.AreEqual(nameof(HomeController.Index), redirectResult.ActionName);
        Assert.AreEqual(MvcNaming.Controller<HomeController>(), redirectResult.ControllerName);
    }

    #endregion

    #region PostCancel()

    [TestMethod]
    public async Task PostCancel_FlashCancelled()
    {
        var controller = CreateControllerAuthenticated(new AutoMocker());

        await controller.PostCancel(CancellationToken.None);

        var flashNotification = controller.TempData.GetFlashNotification();
        Assert.IsNotNull(flashNotification);
        Assert.AreEqual(NotificationBannerType.Default, flashNotification.Type);
        Assert.AreEqual("Email change cancelled", flashNotification.Heading);
        Assert.AreEqual("As you did not complete the email change process, your email change has been cancelled.", flashNotification.Message);
    }

    [TestMethod]
    public async Task PostCancel_RedirectsToHome()
    {
        var controller = CreateControllerAuthenticated(new AutoMocker());

        var result = await controller.PostCancel(CancellationToken.None);

        var redirectResult = TypeAssert.IsType<RedirectToActionResult>(result);
        Assert.AreEqual(nameof(HomeController.Index), redirectResult.ActionName);
        Assert.AreEqual(MvcNaming.Controller<HomeController>(), redirectResult.ControllerName);
    }

    [TestMethod]
    public async Task PostCancel_PresentsErrorView_WhenApiFails()
    {
        var autoMocker = new AutoMocker();
        autoMocker.GetMock<IUsersApiClient>()
            .Setup(x => x.CancelChangeEmailAddress(It.IsAny<Guid>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(RefitTestHelper.CreateProblemResponse(HttpStatusCode.InternalServerError));

        var controller = CreateControllerAuthenticated(autoMocker);

        var result = await controller.PostCancel(CancellationToken.None);

        AssertPresentsEmailUpdateFailedErrorView(result);
    }

    #endregion

    private static void AssertPresentsEmailUpdateFailedErrorView(IActionResult result)
    {
        var viewResult = TypeAssert.IsType<ViewResult>(result);
        Assert.AreEqual(ControllerExtensions.DefaultErrorViewName, viewResult.ViewName);
        var viewModel = TypeAssert.IsViewModelType<ErrorViewModel>(result);
        Assert.AreEqual("System error", viewModel.Heading);
        Assert.AreEqual(
            "An error ocurred while trying to change your email address, please try again.",
            viewModel.Paragraphs.Single());
        Assert.AreEqual("Try again", viewModel.ActionButtonText);
        Assert.AreEqual("/ChangeEmail/Index", viewModel.ActionButtonUrl);
    }

    private static void AssertPresentsEmailMfaSyncFailedErrorView(IActionResult result)
    {
        var viewResult = TypeAssert.IsType<ViewResult>(result);
        Assert.AreEqual(ControllerExtensions.DefaultErrorViewName, viewResult.ViewName);
        var viewModel = TypeAssert.IsViewModelType<ErrorViewModel>(result);
        Assert.AreEqual("System error", viewModel.Heading);
        Assert.AreEqual(
            "Your email address has been updated, however, Multi-factor authentication (MFA) codes will still be sent to your old email address.",
            viewModel.Paragraphs.Single());
        Assert.AreEqual("Try again", viewModel.ActionButtonText);
        Assert.AreEqual("/ChangeEmail/Index", viewModel.ActionButtonUrl);
        Assert.IsNotNull(viewModel.HelpLink);
        Assert.AreEqual("Please ", viewModel.HelpLink.TextBefore);
        Assert.AreEqual(" so that they can resolve this.", viewModel.HelpLink.TextAfter);
    }
}
