import os
from typing import List, Optional, Dict, Any
from dotenv import load_dotenv

load_dotenv()

TWILIO_ACCOUNT_SID = os.getenv("TWILIO_ACCOUNT_SID", "")
TWILIO_AUTH_TOKEN = os.getenv("TWILIO_AUTH_TOKEN", "")
TWILIO_PHONE_NUMBER = os.getenv("TWILIO_PHONE_NUMBER", "")
SMS_GATEWAY_MODE = os.getenv("SMS_GATEWAY_MODE", "twilio")

_twilio_client = None

def get_twilio_client():
    global _twilio_client
    if _twilio_client is None:
        try:
            from twilio.rest import Client
            if TWILIO_ACCOUNT_SID and TWILIO_AUTH_TOKEN:
                _twilio_client = Client(TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN)
        except Exception as e:
            print(f"[SMS Gateway] Failed to initialize Twilio client: {e}")
            _twilio_client = None
    return _twilio_client

def format_disaster_alert_sms(
    taluka: str,
    alert_title: str,
    severity: str = "HIGH",
    shelter_name: str = "Nearest Safe Camp",
    helpline: str = "02352-222233"
) -> str:
    """Formats an official civil disaster emergency SMS."""
    severity_emblem = "🚨 CRITICAL" if severity.upper() == "CRITICAL" else "⚠️ URGENT"
    return (
        f"{severity_emblem} FLOOD ADVISORY // {taluka.upper()} TALUKA:\n"
        f"{alert_title}.\n"
        f"Evacuate low-lying areas to: {shelter_name}.\n"
        f"Civil Helpline: {helpline} (Sahaay EOC)"
    )

import urllib.parse

def send_single_sms(to_number: str, message_body: str) -> Dict[str, Any]:
    """Sends a single emergency SMS via Twilio with detailed status report and WhatsApp fallback link."""
    client = get_twilio_client()

    # Clean destination phone number
    cleaned = str(to_number).strip().replace(" ", "").replace("-", "").replace("(", "").replace(")", "")
    if cleaned.startswith("+91"):
        digits_only = cleaned[3:]
    elif cleaned.startswith("91") and len(cleaned) == 12:
        digits_only = cleaned[2:]
    elif cleaned.startswith("0") and len(cleaned) == 11:
        digits_only = cleaned[1:]
    else:
        digits_only = cleaned

    formatted_e164 = f"+91{digits_only}" if len(digits_only) == 10 else (cleaned if cleaned.startswith("+") else f"+{cleaned}")
    whatsapp_url = f"https://wa.me/{digits_only if len(digits_only) == 10 else cleaned.replace('+', '')}?text={urllib.parse.quote(message_body)}"

    if not client or SMS_GATEWAY_MODE == "mock":
        return {
            "success": True,
            "provider": "Mock Dispatch (Simulator)",
            "to": formatted_e164,
            "status": "simulated_delivered",
            "body": message_body,
            "whatsapp_url": whatsapp_url
        }

    try:
        sender_phone = TWILIO_PHONE_NUMBER
        # Fallback to first incoming phone number on account if available
        if not sender_phone:
            try:
                active_nums = client.incoming_phone_numbers.list(limit=1)
                if active_nums:
                    sender_phone = active_nums[0].phone_number
            except Exception:
                pass

        msg = client.messages.create(
            body=message_body,
            from_=sender_phone,
            to=formatted_e164
        )
        return {
            "success": True,
            "provider": "Twilio SMS",
            "sid": msg.sid,
            "to": formatted_e164,
            "status": msg.status,
            "date_created": str(msg.date_created),
            "whatsapp_url": whatsapp_url
        }
    except Exception as err:
        err_str = str(err)
        print(f"[Twilio SMS Error] to {formatted_e164}: {err_str}")
        
        friendly_error = "Twilio Trial Account restriction: "
        if "572006" in err_str or "template" in err_str.lower():
            friendly_error += "Carrier DLT regulations block unapproved custom SMS to Indian (+91) numbers on free trial. Use 1-Click WhatsApp Broadcast or add a verified trial template."
        elif "422" in err_str or "verified recipient" in err_str.lower():
            friendly_error += f"The phone number {formatted_e164} is not added in Twilio 'Verified Caller IDs'. Add it at console.twilio.com/us1/develop/phone-numbers/manage/verified"
        else:
            friendly_error += err_str

        return {
            "success": False,
            "provider": "Twilio SMS",
            "to": formatted_e164,
            "error": err_str,
            "friendly_error": friendly_error,
            "whatsapp_url": whatsapp_url,
            "note": "For presentation: use the 1-Click WhatsApp Alert button or verify recipient mobile in Twilio Console."
        }

def send_emergency_sms_blast(
    phone_numbers: List[str],
    taluka_name: str,
    alert_title: str,
    severity: str = "HIGH",
    shelter_name: str = "Nearest Safe Camp",
    helpline: str = "02352-222233"
) -> Dict[str, Any]:
    """
    Sends emergency SMS blast to a list of phone numbers for a taluka disaster.
    Falls back gracefully if numbers are not yet verified on trial.
    """
    sms_text = format_disaster_alert_sms(
        taluka=taluka_name,
        alert_title=alert_title,
        severity=severity,
        shelter_name=shelter_name,
        helpline=helpline
    )

    if not phone_numbers:
        # If no explicit numbers, deliver mock sample
        return {
            "success": True,
            "provider": "Twilio SMS Gateway",
            "recipients_queued": 0,
            "sent_count": 0,
            "sample_message": sms_text,
            "note": "No citizen phone numbers provided in batch"
        }

    results = []
    sent_count = 0
    failed_count = 0

    for phone in phone_numbers:
        res = send_single_sms(phone, sms_text)
        results.append(res)
        if res.get("success"):
            sent_count += 1
        else:
            failed_count += 1

    return {
        "success": True,
        "provider": "Twilio SMS Gateway",
        "taluka": taluka_name,
        "message_body": sms_text,
        "recipients_total": len(phone_numbers),
        "sent_count": sent_count,
        "failed_count": failed_count,
        "dispatch_details": results
    }
