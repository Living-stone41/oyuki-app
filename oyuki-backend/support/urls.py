from django.urls import path

from .views import (
    ChatHandoffView, ChatView, MyTicketCloseView, MyTicketDetailView, MyTicketReplyView, MyTicketsView,
    StaffReplyView, StaffStatusView, StaffTicketDetailView, StaffTicketsView,
)

urlpatterns = [
    path("chat/", ChatView.as_view(), name="chat"),
    path("chat/handoff/", ChatHandoffView.as_view(), name="chat-handoff"),

    path("tickets/", MyTicketsView.as_view(), name="my-tickets"),
    path("tickets/<int:pk>/", MyTicketDetailView.as_view(), name="my-ticket-detail"),
    path("tickets/<int:pk>/messages/", MyTicketReplyView.as_view(), name="my-ticket-reply"),
    path("tickets/<int:pk>/close/", MyTicketCloseView.as_view(), name="my-ticket-close"),

    path("staff/tickets/", StaffTicketsView.as_view(), name="staff-tickets"),
    path("staff/tickets/<int:pk>/", StaffTicketDetailView.as_view(), name="staff-ticket-detail"),
    path("staff/tickets/<int:pk>/messages/", StaffReplyView.as_view(), name="staff-ticket-reply"),
    path("staff/tickets/<int:pk>/status/", StaffStatusView.as_view(), name="staff-ticket-status"),
]
