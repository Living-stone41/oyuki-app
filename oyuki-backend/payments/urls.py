from django.urls import path
from .views import (
    AdminPaymentsView, BankDetailsView, InitiatePaymentView, MyPaymentsView,
    ReviewPaymentView, UploadPaymentProofView,
)

urlpatterns = [
    path("bank-details/", BankDetailsView.as_view(), name="bank-details"),
    path("initiate/", InitiatePaymentView.as_view(), name="payment-initiate"),
    path("my-payments/", MyPaymentsView.as_view(), name="my-payments"),
    path("admin-payments/", AdminPaymentsView.as_view(), name="admin-payments"),
    path("admin-payments/<int:pk>/review/", ReviewPaymentView.as_view(), name="payment-review"),
    path("<int:pk>/upload-proof/", UploadPaymentProofView.as_view(), name="payment-upload-proof"),
]