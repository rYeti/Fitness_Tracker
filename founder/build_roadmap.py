"""Builds founder/roadmap.pdf and founder/roadmap.md from one set of data.

Run: pip install reportlab && python3 founder/build_roadmap.py
"""
import os
from datetime import date, timedelta

from reportlab.lib import colors
from reportlab.lib.enums import TA_LEFT
from reportlab.lib.pagesizes import A4, landscape
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import mm
from reportlab.graphics.shapes import Drawing, Rect, String, Line, Polygon
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (BaseDocTemplate, Frame, PageTemplate, Paragraph,
                                Spacer, Table, TableStyle, PageBreak, Flowable,
                                KeepTogether)

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONTS = f"{REPO}/fittnes_tracker/assets/fonts"
for name, file in [("Mont", "Montserrat-Bold"), ("MontSB", "Montserrat-SemiBold"),
                   ("Exo", "Exo2-Regular"), ("ExoM", "Exo2-Medium"), ("ExoB", "Exo2-Bold")]:
    pdfmetrics.registerFont(TTFont(name, f"{FONTS}/{file}.ttf"))

# Design tokens from CLAUDE.md
ORANGE = colors.HexColor("#FF6B3E")
CHARCOAL = colors.HexColor("#333333")
BG = colors.HexColor("#F5F5F5")
GREY = colors.HexColor("#666666")      # secondary text, 5.7:1 on white
RULE = colors.HexColor("#DDDDDD")
BLUE = colors.HexColor("#1E88E5")
GREEN = colors.HexColor("#43A047")
RED = colors.HexColor("#E53935")
ORANGE_TINT = colors.HexColor("#FFE9E1")

PAGE = landscape(A4)
MARGIN = 14 * mm

# ---------------------------------------------------------------- data

START = date(2026, 10, 5)   # Monday of the first week
END = date(2027, 2, 1)      # day 90 after launch
LAUNCH = date(2026, 11, 3)

LANES = {
    "Product": (ORANGE, "Code you write"),
    "Billing & legal": (CHARCOAL, "Dashboards, paperwork"),
    "Marketing": (BLUE, "Posts, page, outreach"),
    "Partnerships": (GREEN, "Organisations"),
}

# (lane, label, start, end)
BARS = [
    ("Product", "Client flow in Safari on iPhone: test and fix", date(2026, 10, 6), date(2026, 10, 30)),
    ("Product", "\"Leave trainer\" button in the client app", date(2026, 10, 12), date(2026, 10, 26)),
    ("Product", "Discount codes at checkout (founding offer)", date(2026, 10, 12), date(2026, 10, 23)),
    ("Product", "Price on each plan card (_TierRow)", date(2026, 10, 19), date(2026, 10, 30)),
    ("Product", "Stripe Tax at checkout (if you charge VAT)", date(2026, 10, 19), date(2026, 11, 2)),
    ("Product", "Trainer sets calorie and macro targets", date(2026, 10, 12), date(2026, 10, 30)),
    ("Product", "\"Are you a trainer?\" link in trainee Settings", date(2026, 11, 9), date(2026, 11, 13)),
    ("Product", "Programme library: save once, assign to many", date(2026, 11, 9), date(2026, 11, 27)),
    ("Product", "Annual plans: a second price per tier", date(2026, 11, 30), date(2026, 12, 11)),
    ("Product", "Weekly check-in forms", date(2026, 12, 7), date(2026, 12, 23)),
    ("Product", "Progress photos and body measurements", date(2027, 1, 4), date(2027, 1, 29)),
    ("Product", "iPhone app: decide from clients per trainer", date(2027, 1, 11), date(2027, 1, 29)),
    ("Billing & legal", "Stripe prices, test then live; trainee Play prices", date(2026, 10, 6), date(2026, 10, 16)),
    ("Billing & legal", "Data processing agreement (AVV) and privacy page", date(2026, 10, 12), date(2026, 10, 30)),
    ("Billing & legal", "Play production release; one real Stripe checkout", date(2026, 10, 19), date(2026, 11, 2)),
    ("Marketing", "List 50 German coaches; engage before messaging", date(2026, 10, 6), date(2026, 11, 2)),
    ("Marketing", "Pre-launch posts: LinkedIn, Reel, Reddit", date(2026, 10, 6), date(2026, 10, 30)),
    ("Marketing", "German landing page, demo video, application form", date(2026, 10, 12), date(2026, 10, 30)),
    ("Marketing", "Outreach and onboarding calls", date(2026, 11, 3), date(2027, 2, 1)),
    ("Marketing", "LinkedIn, 2 posts a week", date(2026, 11, 3), date(2027, 2, 1)),
    ("Marketing", "German search articles, one every 2 to 3 weeks", date(2026, 11, 9), date(2027, 2, 1)),
    ("Marketing", "Paid ads (Meta and Google), once a message converts", date(2026, 12, 7), date(2027, 2, 1)),
    ("Partnerships", "BSA-Akademie / DHfPG student offer", date(2026, 11, 9), date(2027, 1, 29)),
    ("Partnerships", "Bundesverband Personal Training cooperation", date(2026, 11, 9), date(2027, 1, 15)),
]

MILESTONES = [
    (date(2026, 11, 3), "Launch"),
    (date(2026, 12, 3), "Day 30"),
    (date(2027, 1, 2), "Day 60"),
    (date(2027, 2, 1), "Day 90"),
]

# Phases: (title, dates, intro, [(task, where, why)])
PHASES = [
    ("This week", "6 to 12 October 2026",
     "Decisions and dashboard work that everything else waits on.",
     [("Create Solo, Pro and Studio monthly prices in Stripe test mode: €49, €99, €199 net",
       "Stripe dashboard", "Checkout can't open without a price id per tier"),
      ("Set trainee Pro to €4.99 monthly and €34.99 annual, and move existing subscribers to it",
       "Play Console", "€6.99 and €49.99 matched the market leader's list price"),
      ("Change the €4.89 per-seat rule to a €1.50 floor",
       "docs/trainer-licensing.md", "The old rule would price the console out of the market"),
      ("Start the list of 50 German online coaches with 1k to 20k followers",
       "Instagram", "Outreach is the first channel and takes weeks of engaging first"),
      ("LinkedIn post: why you're building it, with one console screenshot",
       "LinkedIn", "Starts the audience four weeks before launch")]),
    ("Before launch", "13 October to 2 November",
     "The launch blockers, client targets, and the assets launch day needs.",
     [("Let the trainer set a client's calorie and macro targets",
       "TrainerConsoleController + console Nutrition", "Nutrition coaching needs targets; the goal already syncs in the client's settings"),
      ("Test the whole client flow in Safari on an iPhone and fix what breaks",
       "Client app (web)", "About a third of clients are on iPhone; there's no iPhone app yet"),
      ("Add a \"Leave trainer\" button (the API already has DELETE api/TrainerClient/{id})",
       "Client app", "Today a client can only leave by deleting their account"),
      ("Allow discount codes at checkout and create the founding coupon: 40% off, 12 months, 25 uses",
       "TrainerLicenceService + Stripe", "Checkout has no discount option today"),
      ("Show the price on each plan card, read from Stripe",
       "licence_screen.dart", "Trainers first see a price at Stripe Checkout today"),
      ("Data processing agreement template, and a privacy page that covers trainer access",
       "Legal", "German trainers hold health data and will ask for one"),
      ("Confirm the database region before the page says \"servers in Frankfurt\"",
       "Hosting", "Only the API's region is in the repo"),
      ("Release to Play's production track; go live in Stripe and prove it with one real checkout",
       "Play Console, Stripe", "Clients can't install an internal build"),
      ("German landing page, 90-second demo video, founding-coach application form",
       "founder/landing-page.md", "What every launch post links to"),
      ("Posts: LinkedIn price carousel (13 Oct), Instagram Reel and Reddit feedback post (20 Oct), founding-coach call (27 Oct)",
       "LinkedIn, Instagram, r/personaltraining", "Builds the list launch day sends to")]),
    ("Launch day", "Tuesday 3 November",
     "Three platforms. Product Hunt, Hacker News and X don't reach German trainers.",
     [("LinkedIn post at 08:00 in German with the demo video; link in the first comment",
       "LinkedIn", "Main channel for German trainers and studio owners"),
      ("Demo Reel and a Story linking to the application form",
       "Instagram", "Where online coaches spend their day"),
      ("20 personal messages to coaches you've already engaged with",
       "Instagram", "The highest-converting thing you can do on day one"),
      ("Follow-up on r/personaltraining, only if its rules allow it",
       "Reddit", "\"You told me X, here's what I changed\"")]),
    ("Days 1 to 30", "3 November to 3 December",
     "Get the first coaches working, by hand.",
     [("Five paid 45-minute onboarding sessions, €30 each; set up their first client with them",
       "Calls", "Best spend under €200: activation, insight, later a quote"),
      ("Programme library: save a plan once, assign a copy to many clients",
       "Workout Builder, new trainer-owned table", "Nobody rebuilds \"Upper/Lower 4x\" for 20 clients"),
      ("Add \"Are you a trainer?\" to trainee Settings, linking to the coach page",
       "Trainee app", "Every coached client is a possible referral"),
      ("Email BSA-Akademie / DHfPG and the Bundesverband Personal Training",
       "Email", "Partnerships take 1 to 4 months to land"),
      ("Publish the pricing calculator article",
       "Website", "Trainers search for how to price their coaching"),
      ("If RevenueCat Experiments is on your plan: trainee annual €34.99 against €39.99 for 4 weeks",
       "RevenueCat", "Settles the trainee price with data")]),
    ("Days 31 to 60", "4 December to 2 January",
     "Add what the first 30 days showed is worth adding.",
     [("Weekly check-in form: a few questions the client answers every week, shown in the console",
       "Client app + console", "The core ritual of online coaching; ready before the January rush"),
      ("Annual plans: a second Stripe price per tier, \"2 months free\"",
       "LicencePlanCatalog, checkout", "One price per tier today, so annual can't be sold"),
      ("Start Meta ads (€200) and Google Ads (€150) once one outreach message clearly converts",
       "Meta, Google", "Before that, ads only test the ad"),
      ("Ask the first coaches for a quote with a number, after 30 days of use",
       "Calls", "Social proof for the page, never paid for"),
      ("Software comparison and training-plan template articles",
       "Website", "Search traffic arrives in 3 to 6 months")]),
    ("Days 61 to 90", "3 January to 1 February 2027",
     "January rush. Then decide what the numbers say.",
     [("Progress photos and body measurements (waist, hips, body fat)",
       "Client app + console", "For weight-loss clients, photos are the progress; reuse the encrypted chat storage"),
      ("Run the decision triggers on the metrics page",
       "Metrics", "Prices and tiers move on evidence, not hunches"),
      ("Decide on an iPhone app, from clients per active trainer",
       "Product", "If iPhone clients aren't joining, this is the bottleneck"),
      ("Data protection and macros articles",
       "Website", "Data protection is the trust question German trainers ask"),
      ("Register on FIBO's matchmaking platform for 8 to 11 April 2027, Cologne",
       "fibo.com", "Book meetings before the fair fills up")]),
    ("After day 90", "February 2027 onwards",
     "In order. Re-rank with what trainers asked for in onboarding calls.",
     [("Exercise videos the trainer records and attaches to an exercise",
       "Exercise library + attachment store", "Competitors ship 400 to 3,000 videos; coaches prefer their own cues"),
      ("Trainer pushes one of the client app's meal templates to a client",
       "Meal templates", "A cheap first step towards meal plans"),
      ("Habits and daily tasks: water, steps, sleep",
       "Client app + console", "Everfit and Trainerize have them; there's no water tracking today"),
      ("Steps and sleep from Health Connect and Apple Health",
       "Client app", "Trainerize also syncs Garmin, Fitbit and Withings"),
      ("Automatic weekly check-in reminder",
       "Notifications", "Saves the trainer sending it by hand"),
      ("Taking payments for the trainer, only when Solo moves towards €79",
       "Stripe", "Real work and regulated; German trainers often invoice by bank transfer")]),
]

# Competitor gaps: (priority, gap, today, who has it, size estimate, when)
GAPS = [
    ("1", "Trainer sets calorie and macro targets", "Nutrition is read-only for the trainer",
     "Nutrilize, Everfit, Trainerize", "S", "Before launch"),
    ("2", "Programme library: save once, assign to many", "Built-in templates only; every plan built per client",
     "Hevy Coach, Everfit, Nutrilize", "M", "Days 1 to 30"),
    ("3", "Weekly check-in forms", "None",
     "Everfit, Trainerize, Nutrilize", "M", "Days 31 to 60"),
    ("4", "Progress photos and body measurements", "Weight only",
     "Trainerize, Everfit, Hevy Coach", "L", "Days 61 to 90"),
    ("5", "Exercise demonstrations", "Text descriptions only",
     "Hevy Coach (400+), Nutrilize (1,000+), TrueCoach (3,000+)", "M", "After day 90"),
    ("6", "iPhone app", "Browser only",
     "All of them", "L", "Decide in January"),
]

METRICS = [
    ("Trainer signups (free)", "15", "40", "80", "More outreach; test a second post angle"),
    ("Trainers with a client joined within 7 days", "40%", "45%", "50%", "Join the setup call; find the step that stops them"),
    ("Clients per active trainer", "2", "3", "4", "Ask why the rest didn't move (likely iPhone)"),
    ("Paying trainers", "3", "10", "25", "Phone the trial users who didn't pay"),
    ("Clients logging something each week", "60%", "60%", "65%", "Look at what the app asks of them on day 1"),
]

TRIGGERS = [
    ("Trial-to-paid above 40% across 30 trials", "Raise Solo from €49 to €59"),
    ("More than 30% of free trainers stall at 3 clients", "Add a 5-seat tier at €25 (a new tier in code)"),
    ("Studio converts under half as often as Pro", "Drop Studio from €199 to €179"),
    ("Few trial starts", "Extend the trial to 30 days, still with a card"),
    ("Client billing or a branded app ships", "Move Solo towards €79"),
]

PRICES = [
    ("Free", "3", "€0", "No"),
    ("Solo", "10", "€49", "Yes"),
    ("Pro", "30", "€99", "Yes"),
    ("Studio", "100", "€199", "Yes"),
]

# ---------------------------------------------------------------- styles

def style(name, font, size, lead=None, color=CHARCOAL, **kw):
    return ParagraphStyle(name, fontName=font, fontSize=size,
                          leading=lead or size * 1.3, textColor=color, **kw)

H1 = style("h1", "Mont", 28, 34)
H2 = style("h2", "Mont", 17, 22, spaceAfter=4)
H3 = style("h3", "MontSB", 11.5, 15)
BODY = style("body", "Exo", 10, 14)
SMALL = style("small", "Exo", 8.5, 11.5, GREY)
CELL = style("cell", "Exo", 9, 12)
CELLB = style("cellb", "ExoM", 9, 12)
CELLH = style("cellh", "ExoB", 8.5, 11, colors.white)
KPI_NUM = style("kpin", "Mont", 17, 21)
KPI_LBL = style("kpil", "ExoM", 9, 12, GREY)


class Checkbox(Flowable):
    def __init__(self, size=9):
        super().__init__()
        self.size = size
        self.width = self.height = size

    def draw(self):
        self.canv.setStrokeColor(CHARCOAL)
        self.canv.setLineWidth(0.8)
        self.canv.roundRect(0, 0, self.size, self.size, 1.5)


def p(text, st=BODY):
    return Paragraph(text, st)


def header_footer(canvas, doc):
    w, h = PAGE
    canvas.saveState()
    canvas.setFillColor(CHARCOAL)
    canvas.rect(0, h - 8 * mm, w, 8 * mm, stroke=0, fill=1)
    canvas.setFillColor(ORANGE)
    canvas.rect(0, h - 8 * mm, 40 * mm, 8 * mm, stroke=0, fill=1)
    canvas.setFillColor(colors.white)
    canvas.setFont("Mont", 9)
    canvas.drawString(MARGIN, h - 5.4 * mm, "FORGEFORM")
    canvas.setFont("Exo", 8.5)
    canvas.drawRightString(w - MARGIN, h - 5.4 * mm, "Launch roadmap · Trainer Console, Germany")
    canvas.setFillColor(GREY)
    canvas.setFont("Exo", 8)
    canvas.drawString(MARGIN, 7 * mm, "Built 6 October 2026 from founder/pricing-strategy.md, landing-page.md, go-to-market.md and competitor-gaps.md")
    canvas.drawRightString(w - MARGIN, 7 * mm, f"Page {doc.page}")
    canvas.restoreState()


# ---------------------------------------------------------------- gantt

def gantt(width):
    label_w = 235
    weeks = (END - START).days // 7 + 1           # 18 week columns
    col_w = (width - label_w) / weeks
    px_day = col_w / 7
    row_h = 13.5
    head_h = 34
    lanes_order = list(LANES)
    rows = []
    for lane in lanes_order:
        rows.append(("lane", lane))
        rows += [("bar", b) for b in BARS if b[0] == lane]
    height = head_h + row_h * len(rows) + 6
    d = Drawing(width, height)

    def x_of(day):
        return label_w + (day - START).days * px_day

    top = height - head_h
    # week columns and month labels
    month_seen = set()
    for i in range(weeks):
        wk = START + timedelta(weeks=i)
        x = label_w + i * col_w
        if i % 2 == 0:
            d.add(Rect(x, 0, col_w, top, fillColor=BG, strokeColor=None))
        d.add(String(x + 2, top + 4, wk.strftime("%d"), fontName="Exo", fontSize=7, fillColor=GREY))
        key = (wk.year, wk.month)
        if key not in month_seen:
            month_seen.add(key)
            d.add(String(x + 2, top + 16, wk.strftime("%b %Y"), fontName="ExoB", fontSize=8, fillColor=CHARCOAL))
    d.add(Line(label_w, top, width, top, strokeColor=RULE, strokeWidth=0.8))

    y = top
    for kind, item in rows:
        y -= row_h
        if kind == "lane":
            color, _ = LANES[item]
            d.add(Rect(0, y + 3, 4, row_h - 6, fillColor=color, strokeColor=None))
            d.add(String(9, y + 4.5, item.upper(), fontName="Mont", fontSize=8, fillColor=CHARCOAL))
            d.add(Line(0, y, width, y, strokeColor=RULE, strokeWidth=0.4))
        else:
            lane, label, s, e = item
            color, _ = LANES[lane]
            d.add(String(9, y + 4.5, label, fontName="Exo", fontSize=7.8, fillColor=CHARCOAL))
            x0, x1 = x_of(s), x_of(e + timedelta(days=1))
            d.add(Rect(x0, y + 3.5, max(x1 - x0, 3), row_h - 7, rx=3.5, ry=3.5,
                       fillColor=color, strokeColor=None))

    # milestones: dashed line, diamond and label
    for day, name in MILESTONES:
        x = x_of(day)
        d.add(Line(x, 0, x, top, strokeColor=RED, strokeWidth=0.9, strokeDashArray=[2, 2]))
        r = 4
        d.add(Polygon([x, top + r, x + r, top, x, top - r, x - r, top], fillColor=RED, strokeColor=None))
        d.add(String(x + 5, top - 10, name, fontName="ExoB", fontSize=7.5, fillColor=RED))
    return d


# ---------------------------------------------------------------- tables

def grid_table(data, widths, header=True, zebra=True):
    t = Table(data, colWidths=widths, repeatRows=1 if header else 0)
    st = [
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("LEFTPADDING", (0, 0), (-1, -1), 6),
        ("RIGHTPADDING", (0, 0), (-1, -1), 6),
        ("TOPPADDING", (0, 0), (-1, -1), 4),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
        ("LINEBELOW", (0, 0), (-1, -1), 0.4, RULE),
    ]
    if header:
        st += [("BACKGROUND", (0, 0), (-1, 0), CHARCOAL)]
    if zebra:
        for r in range(1 if header else 0, len(data)):
            if r % 2 == 0:
                st.append(("BACKGROUND", (0, r), (-1, r), BG))
    t.setStyle(TableStyle(st))
    return t


def kpi_tiles(width):
    tiles = [
        ("3 Nov 2026", "Launch day"),
        ("€49 · €99 · €199", "Trainer plans per month, net"),
        ("€4.99 · €34.99", "Trainee Pro, monthly · yearly"),
        ("25", "Paying trainers by day 90"),
    ]
    data = [[Table([[p(n, KPI_NUM)], [p(l, KPI_LBL)]], colWidths=[width / 4 - 16])
             for n, l in tiles]]
    t = Table(data, colWidths=[width / 4] * 4)
    st = [("VALIGN", (0, 0), (-1, -1), "TOP"),
          ("LEFTPADDING", (0, 0), (-1, -1), 10), ("TOPPADDING", (0, 0), (-1, -1), 10),
          ("BOTTOMPADDING", (0, 0), (-1, -1), 10)]
    for i in range(4):
        st += [("BACKGROUND", (i, 0), (i, 0), BG),
               ("LINEABOVE", (i, 0), (i, 0), 3, ORANGE)]
    t.setStyle(TableStyle(st))
    return t


def callout(title, text, width, tint=ORANGE_TINT, bar=ORANGE):
    t = Table([[p(title, H3)], [p(text, BODY)]], colWidths=[width])
    t.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, -1), tint),
        ("LINEBEFORE", (0, 0), (0, -1), 4, bar),
        ("LEFTPADDING", (0, 0), (-1, -1), 12), ("RIGHTPADDING", (0, 0), (-1, -1), 12),
        ("TOPPADDING", (0, 0), (0, 0), 10), ("BOTTOMPADDING", (0, -1), (-1, -1), 10),
    ]))
    return t


# ---------------------------------------------------------------- build pdf

def build_pdf(path):
    w, h = PAGE
    frame = Frame(MARGIN, 12 * mm, w - 2 * MARGIN, h - 12 * mm - 14 * mm, id="f",
                  leftPadding=0, rightPadding=0, topPadding=0, bottomPadding=0)
    doc = BaseDocTemplate(path, pagesize=PAGE, title="ForgeForm launch roadmap",
                          author="ForgeForm", subject="Trainer Console launch, Germany",
                          pageTemplates=[PageTemplate(id="p", frames=[frame], onPage=header_footer)])
    W = w - 2 * MARGIN
    s = []

    # Page 1: summary
    s += [p("Launch roadmap", H1),
          p("ForgeForm Trainer Console for German personal trainers and online coaches, "
            "then the trainee app. 6 October 2026 to 1 February 2027.", style("sub", "Exo", 12, 16, GREY)),
          Spacer(1, 14), kpi_tiles(W), Spacer(1, 16)]
    half = W / 2 - 8
    price_rows = [[p("Plan", CELLH), p("Clients", CELLH), p("Per month, net", CELLH), p("Pro for clients", CELLH)]]
    price_rows += [[p(a, CELLB), p(b, CELL), p(c, CELL), p(d_, CELL)] for a, b, c, d_ in PRICES]
    left = [p("Prices to set this week", H2), grid_table(price_rows, [half * .25] * 4), Spacer(1, 6),
            p("Founding coaches: 40% off for 12 months, first 25 (Solo €29, Pro €59, Studio €119). "
              "Trainee Pro: €4.99 a month, €34.99 a year (42% off), 2-week trial.", SMALL)]
    right = [p("Six things before launch", H2)]
    for i, t_ in enumerate(["Trainer can set a client's calorie and macro targets",
                            "Client flow works in Safari on iPhone",
                            "Stripe live, proven with one real checkout",
                            "App on Play's production track",
                            "Data processing agreement and privacy page",
                            "\"Leave trainer\" button in the client app"], 1):
        right.append(Table([[p(f"{i}", style("n", "Mont", 11, 14, ORANGE)), p(t_, BODY)]],
                           colWidths=[18, half - 18],
                           style=[("LEFTPADDING", (0, 0), (-1, -1), 0), ("BOTTOMPADDING", (0, 0), (-1, -1), 3)]))
    right += [Spacer(1, 8),
              callout("Biggest risk: iPhone clients",
                      "About a third of phones sold in Germany are iPhones, and ForgeForm has no iPhone app. "
                      "A coach with 10 clients has about 3 who must use the browser. A coach who can't move "
                      "the whole roster won't move any of it.", half)]
    s.append(Table([[left, right]], colWidths=[W / 2, W / 2],
                   style=[("VALIGN", (0, 0), (-1, -1), "TOP"), ("LEFTPADDING", (0, 0), (-1, -1), 0)]))
    s.append(PageBreak())

    # Page 2: timeline
    s += [p("Timeline", H2),
          p("Weeks start on Monday. Red lines mark launch and the day 30, 60 and 90 reviews.", SMALL),
          Spacer(1, 8), gantt(W), Spacer(1, 8)]
    def swatch(c):
        sw = Drawing(10, 10)
        sw.add(Rect(0, 1, 9, 9, rx=2, ry=2, fillColor=c, strokeColor=None))
        return sw
    legend = [[Table([[swatch(c), p(f"<b>{n}</b>: {d_}", CELL)]], colWidths=[14, W / 4 - 24],
                     style=[("LEFTPADDING", (0, 0), (-1, -1), 0), ("VALIGN", (0, 0), (-1, -1), "MIDDLE")])
               for n, (c, d_) in LANES.items()]]
    s.append(Table(legend, colWidths=[W / 4] * 4, style=[("LEFTPADDING", (0, 0), (-1, -1), 0), ("RIGHTPADDING", (0, 0), (-1, -1), 0)]))
    s.append(PageBreak())

    # Phase pages
    for i, (title, dates, intro, tasks) in enumerate(PHASES):
        rows = [[p("", CELLH), p("Task", CELLH), p("Where", CELLH), p("Why", CELLH)]]
        rows += [[Checkbox(), p(t_, CELL), p(wh, CELL), p(why, CELL)] for t_, wh, why in tasks]
        block = [p(f"{title}  <font name='Exo' size='11' color='#666666'>{dates}</font>", H2),
                 p(intro, BODY), Spacer(1, 6),
                 grid_table(rows, [20, W * 0.47, W * 0.18, W * 0.35 - 20]), Spacer(1, 16)]
        s.append(KeepTogether(block))

    s.append(PageBreak())

    # Competitor gaps
    grows = [[p(x, CELLH) for x in ["#", "Missing", "Today", "Competitors with it", "Size", "When"]]]
    grows += [[p(a, CELLB), p(b, CELLB), p(c, CELL), p(d_, CELL), p(e, CELL), p(f, CELL)]
              for a, b, c, d_, e, f in GAPS]
    s += [p("What's missing to compete", H2),
          p("From the code on 6 October 2026, against what each competitor's own site lists. "
            "Size is an estimate: S about a week, M two to three weeks, L a month or more. "
            "Full write-up: founder/competitor-gaps.md.", SMALL), Spacer(1, 6),
          grid_table(grows, [W * .04, W * .25, W * .23, W * .26, W * .06, W * .16]), Spacer(1, 16),
          callout("Where ForgeForm is already ahead",
                  "Nutrition included rather than an add-on, with German BLS food data and per-client micronutrient pins. "
                  "End-to-end encrypted chat with photos, video and voice notes. Live updates as a client logs. "
                  "A trainee app that works offline and that clients keep after the coaching ends.", W,
                  tint=colors.HexColor("#E8F5E9"), bar=GREEN),
          Spacer(1, 12),
          p("Fine to skip for now: branded app, booking, AI plan generation, group communities. "
            "They belong to the Studio market and are why ForgeForm prices below Nutrilize and Coachway.", BODY),
          PageBreak()]

    # Metrics and triggers
    mrows = [[p(x, CELLH) for x in ["Metric", "Day 30", "Day 60", "Day 90", "If below target"]]]
    mrows += [[p(a, CELLB), p(b, CELL), p(c, CELL), p(d_, CELL), p(e, CELL)] for a, b, c, d_, e in METRICS]
    trows = [[p("When", CELLH), p("Then", CELLH)]]
    trows += [[p(a, CELL), p(b, CELLB)] for a, b in TRIGGERS]
    s += [p("What to measure", H2),
          p("Targets are estimates; replace them after day 30. Measure with queries on the API's database "
            "(TrainerLicences, TrainerClients) and the Stripe dashboard.", SMALL), Spacer(1, 6),
          grid_table(mrows, [W * .30, W * .09, W * .09, W * .09, W * .43]), Spacer(1, 18),
          p("Decision triggers", H2),
          p("Check these at each review. Prices change on evidence, never more than one at a time.", SMALL),
          Spacer(1, 6), grid_table(trows, [W * .5, W * .5]), Spacer(1, 18),
          p("Budget, from month 2", H2),
          p("€0 for outreach, LinkedIn, Reddit and articles. €150 for five paid onboarding sessions (month 1). "
            "€200 Meta ads boosting the demo Reel and €150 Google Ads on \"Online Coaching Software\", "
            "once outreach shows which message converts.", BODY)]

    doc.build(s)


# ---------------------------------------------------------------- markdown twin

def build_md(path):
    out = ["# ForgeForm launch roadmap", "",
           "Trainer Console for German personal trainers and online coaches, then the trainee app. "
           "6 October 2026 to 1 February 2027. The PDF version is `founder/roadmap.pdf`; both are built "
           "from the same data.", "",
           "## Prices to set this week", "",
           "| Plan | Clients | Per month, net | Pro for clients |", "|---|---|---|---|"]
    out += [f"| {a} | {b} | {c} | {d_} |" for a, b, c, d_ in PRICES]
    out += ["", "Founding coaches: 40% off for 12 months, first 25. Trainee Pro: €4.99 a month, €34.99 a year.", "",
            "## Milestones", ""]
    out += [f"- **{n}:** {d_.strftime('%d %B %Y').lstrip('0')}" for d_, n in MILESTONES]
    out += ["", "## Timeline", "", "| Lane | Work | From | To |", "|---|---|---|---|"]
    out += [f"| {l} | {t_} | {s_.strftime('%d %b')} | {e.strftime('%d %b')} |" for l, t_, s_, e in BARS]
    for title, dates, intro, tasks in PHASES:
        out += ["", f"## {title} ({dates})", "", intro, ""]
        out += [f"- [ ] {t_}. *{wh}*: {why}." for t_, wh, why in tasks]
    out += ["", "## What's missing to compete", "",
            "Full write-up: `founder/competitor-gaps.md`. Size: S about a week, M two to three weeks, L a month or more (estimates).", "",
            "| # | Missing | Today | Competitors with it | Size | When |", "|---|---|---|---|---|---|"]
    out += [f"| {a} | {b} | {c} | {d_} | {e} | {f} |" for a, b, c, d_, e, f in GAPS]
    out += ["", "## What to measure", "", "| Metric | Day 30 | Day 60 | Day 90 | If below target |",
            "|---|---|---|---|---|"]
    out += [f"| {a} | {b} | {c} | {d_} | {e} |" for a, b, c, d_, e in METRICS]
    out += ["", "## Decision triggers", "", "| When | Then |", "|---|---|"]
    out += [f"| {a} | {b} |" for a, b in TRIGGERS]
    out.append("")
    with open(path, "w") as f:
        f.write("\n".join(out))


if __name__ == "__main__":
    build_pdf(f"{REPO}/founder/roadmap.pdf")
    build_md(f"{REPO}/founder/roadmap.md")
    print("ok")
