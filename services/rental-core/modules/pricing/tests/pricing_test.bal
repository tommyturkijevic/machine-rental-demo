import ballerina/test;

final Machine & readonly MINI = {id: "m", name: "Minigrävare 1,8 t", category: "excavators", dailyRate: 1450, weeklyRate: 5200, deposit: 5000};
final Machine & readonly SAX = {id: "s", name: "Saxlift 8 m", category: "lifts", dailyRate: 890, weeklyRate: 3100, deposit: 3000};

@test:Config {}
function weekIsNeverWorseFromFiveDays() {
    test:assertEquals(rent(1450, 5200, 1), 1450d);
    test:assertEquals(rent(1450, 5200, 3), 4350d);
    test:assertEquals(rent(1450, 5200, 5), 5200d);
    test:assertEquals(rent(1450, 5200, 8), 6650d);
    test:assertEquals(rent(1450, 5200, 12), 10400d);
    foreach int d in 5 ... 7 {
        test:assertEquals(rent(1450, 5200, d), 5200d);
    }
}

// The booking request in the wireframes: five days, 8 % agreement, zone 2, damage waiver.
@test:Config {}
function skolaMolndal() {
    Price p = price([MINI, SAX], 5, false, 8, 2, [], true);
    test:assertEquals([p.rental, p.discount, p.transport, p.waiver, p.net, p.deposit], [8300d, 664d, 1900d, 611d, 10147d, 8000d]);
}

// The damage story: 9 464 kr excluding VAT with the edited charge of 2 500 kr.
@test:Config {}
function invoice0318() {
    decimal net = price([MINI], 5, false, 8, 1, [], false).net;
    test:assertEquals(fuelCharge(40, 100, 30), 880d);
    test:assertEquals(net + fuelCharge(40, 100, 30) + 2500d, 9464d);
    test:assertEquals((net + 880d + 2500d) * (1d + VAT), 11830d);
}

@test:Config {}
function weekendDealIsForLiftsAndToolsOnly() {
    test:assertEquals(price([SAX], 4, true, 0, (), [], false).net, 890d);
    test:assertEquals(price([MINI], 4, true, 0, (), [], false).net, 5200d);
}
