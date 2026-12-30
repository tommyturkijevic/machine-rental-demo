// Fixed pricing rules (DOMAIN_MODEL section 3). No database and no model: the same input always gives the same price.
public const decimal WAIVER_PCT = 8;
public const decimal FUEL_PER_LITRE = 22.5;
public const decimal FUEL_FEE = 250;
public const decimal CLEANING = 650;
public const decimal VAT = 0.25;
public const decimal DISCOUNT_LIMIT = 10;

public type Machine record {|
    string id;
    string name;
    string category;
    decimal dailyRate;
    decimal weeklyRate;
    decimal deposit;
    int quantity = 1;
|};

public type Extra record {|
    string id;
    string name;
    decimal price;
    string per = "RENTAL";
|};

public type Line record {|
    string lineType;
    string? modelId = ();
    string description;
    int quantity;
    int? days = ();
    decimal unitPrice;
    decimal amount;
|};

public type Price record {|
    Line[] lines;
    int days;
    int chargedDays;
    decimal rental;
    decimal discount;
    decimal transport;
    decimal addons;
    decimal waiver;
    decimal net;
    decimal vat;
    decimal gross;
    decimal deposit;
|};

public isolated function transportFee(int zone) returns decimal => zone <= 1 ? 650 : (zone == 2 ? 950 : 1450);

# The cheapest combination of whole weeks and single days.
public isolated function rent(decimal daily, decimal weekly, int days) returns decimal {
    decimal best = daily * days;
    foreach int w in 1 ... (days + 6) / 7 {
        int rest = days - 7 * w;
        best = decimal:min(best, weekly * w + (rest > 0 ? daily * rest : 0));
    }
    return best;
}

# Friday to Monday counts as one day for lifts and small tools.
public isolated function chargedDays(string category, int days, boolean weekend) returns int =>
    weekend && (category == "lifts" || category == "small-tools") ? 1 : days;

public isolated function fuelCharge(int tankLitres, int outPct, int inPct) returns decimal {
    int missing = outPct - inPct;
    return tankLitres == 0 || missing <= 0 ? 0 : (<decimal>(tankLitres * missing) / 100 * FUEL_PER_LITRE + FUEL_FEE).round();
}

public isolated function price(Machine[] machines, int days, boolean weekend, decimal agreementPct, int? zone, Extra[] extras, boolean waiver, decimal manualPct = 0) returns Price {
    Line[] lines = [];
    decimal rental = 0;
    decimal deposit = 0;
    int charged = days;
    foreach Machine m in machines {
        int d = chargedDays(m.category, days, weekend);
        charged = int:min(charged, d);
        decimal unit = rent(m.dailyRate, m.weeklyRate, d);
        rental += unit * m.quantity;
        deposit += m.deposit * m.quantity;
        lines.push({lineType: "RENTAL", modelId: m.id, description: m.name, quantity: m.quantity, days: d, unitPrice: unit, amount: unit * m.quantity});
    }
    decimal agreement = (rental * agreementPct / 100).round();
    decimal manual = ((rental - agreement) * manualPct / 100).round();
    if agreement > 0d {
        lines.push({lineType: "DISCOUNT", description: string `Ramavtal ${agreementPct.round()} %`, quantity: 1, unitPrice: -agreement, amount: -agreement});
    }
    if manual > 0d {
        lines.push({lineType: "DISCOUNT", description: string `Manuell rabatt ${manualPct.round(1)} %`, quantity: 1, unitPrice: -manual, amount: -manual});
    }
    decimal addons = 0;
    foreach Extra e in extras {
        int q = e.per == "WEEK" ? (days + 6) / 7 : 1;
        addons += e.price * q;
        lines.push({lineType: "ADDON", description: e.name, quantity: q, unitPrice: e.price, amount: e.price * q});
    }
    decimal w = waiver ? ((rental - agreement - manual) * WAIVER_PCT / 100).round() : 0;
    if waiver {
        lines.push({lineType: "WAIVER", description: "Skadereducering 8 %", quantity: 1, unitPrice: w, amount: w});
    }
    decimal transport = zone is int ? 2 * transportFee(zone) : 0;
    if zone is int {
        lines.push({lineType: "TRANSPORT", description: string `Transport zon ${zone} (leverans + hämtning)`, quantity: 2, unitPrice: transportFee(zone), amount: transport});
    }
    decimal net = rental - agreement - manual + addons + w + transport;
    return {lines, days, chargedDays: charged, rental, discount: agreement + manual, transport, addons, waiver: w, net, vat: net * VAT, gross: net * (1 + VAT), deposit};
}
